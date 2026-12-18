import 'dart:async';

import 'package:battle_client/battle_client.dart';
import 'package:battle_protocol/battle_protocol.dart';
import 'package:battle_team/battle/data/battle_repository.dart';
import 'package:battle_team/battle/data/battle_snapshot.dart';
import 'package:battle_team/battle/data/order_sender.dart';
import 'package:battle_team/battle/data/storage_place.dart';
import 'package:bloc/bloc.dart';
import 'package:equatable/equatable.dart';
import 'package:logging/logging.dart';

part 'shop_state.dart';

/// {@template shop_cubit}
/// The shop (M7 Issue 7): what the battle lets the section buy, with prices,
/// the section's money, and the orders `BuyUnit` and `BuyWeapon`.
///
/// What is on sale comes from the host (its `Roster`), never from data in the
/// app. A cubit of its own on the same repository as the other feature
/// cubits, fed by `repository.snapshots`. It computes no rule (decision 3):
/// the client's pre-check tells the buttons what the host will refuse (room,
/// lock, enemy at the portal, money), for display only, and an order it
/// expects refused is not sent; a refusal it missed shows as the host's. A
/// bought unit arrives through the normal stream, next to the portal (HQ-46).
///
/// The lock runs out between the host's messages, so the cubit looks at the
/// battle time again every second and puts what changed in the state: the
/// lock's remaining time and what each purchase expects.
///
/// It logs on `battle_team.ShopCubit`: each order and its answer. Never a
/// unit or a position (decision 237).
/// {@endtemplate}
class ShopCubit extends Cubit<ShopState> {
  /// {@macro shop_cubit}
  new({required this._repository, required this._preCheck})
    : super(const ShopState());

  /// Where the battle's data comes from, the battle cubit's own.
  final BattleRepository _repository;

  /// What the client expects the host to refuse (stack decision 8).
  final OrderPreCheck _preCheck;

  static final _log = Logger('battle_team.ShopCubit');

  StreamSubscription<BattleSnapshot>? _subscription;
  Timer? _timer;

  /// Starts to follow the section's view, and the battle time every second.
  /// Call it before the battle cubit connects, so that no snapshot is missed.
  void start() {
    _subscription = _repository.snapshots.listen(_onSnapshot);
    _timer = Timer.periodic(
      const Duration(seconds: 1),
      (_) => _emitChecked(state),
    );
  }

  void _onSnapshot(BattleSnapshot snapshot) {
    final team = snapshot.team;
    _emitChecked(
      state.copyWith(
        roster: snapshot.roster,
        section: snapshot.section,
        units: snapshot.units,
        team: team,
        sectionId: snapshot.sectionId,
        portal: () => storagePlaceOf(
          snapshot.units.values,
          snapshot.team,
          _preCheck.units,
        ),
        revision: state.revision + 1,
      ),
    );
  }

  /// Emits [next] with the lock and the purchases as they stand at the
  /// battle time now; nothing when none of it changed.
  void _emitChecked(ShopState next) {
    final time = _repository.battleTime;
    final until = next.section?.lockedUntil;
    final roster = next.roster;
    emit(
      next.copyWith(
        lockRemaining: () =>
            until != null && time != null && until > time ? until - time : null,
        unitChecks: {
          for (final unit in roster?.units ?? const <RosterUnit>[])
            unit.unitType: _checkUnit(next, unit, time),
        },
        weaponChecks: {
          for (final weapon in roster?.weapons ?? const <RosterWeapon>[])
            weapon.weapon: _checkWeapon(next, weapon),
        },
      ),
    );
  }

  /// What the client expects of buying [unit] in [shop] at [time] (ECO-04,
  /// HQ-46): the enemies it knows are the ones the section sees; an unseen
  /// one blocks all the same and only the host says so (decision 237).
  PreChecked _checkUnit(ShopState shop, RosterUnit unit, Duration? time) {
    final section = shop.section;
    final team = shop.team;
    if (section == null || time == null || team == null) {
      return const PreCheckPassed();
    }
    return _preCheck.buyUnit(
      unit: unit,
      section: section,
      owned: shop.ownUnits,
      team: team,
      portal: shop.portal,
      seen: shop.units.values,
      time: time,
    );
  }

  /// What the client expects of buying [weapon] in [shop] (COMBAT-27).
  /// Before the host's first view it expects nothing: the host decides.
  PreChecked _checkWeapon(ShopState shop, RosterWeapon weapon) {
    final section = shop.section;
    if (section == null) {
      return const PreCheckPassed();
    }
    return _preCheck.buyWeapon(weapon: weapon, section: section);
  }

  /// Buys a unit of [unitType] from the roster (ECO-04, ECO-05).
  Future<void> buyUnit(String unitType) async {
    final unit = state.roster?.units
        .where((unit) => unit.unitType == unitType)
        .firstOrNull;
    if (unit == null) return;
    final check = _checkUnit(state, unit, _repository.battleTime);
    if (check case PreCheckRefused(:final reason)) {
      _refuse('buy_unit', unitType, reason);
      return;
    }
    await _order('buy_unit', unitType, BuyUnit(unitType: unitType));
  }

  /// Buys [weapon] from the roster, for the section's storage (COMBAT-27).
  Future<void> buyWeapon(String weapon) async {
    final item = state.roster?.weapons
        .where((item) => item.weapon == weapon)
        .firstOrNull;
    if (item == null) return;
    if (_checkWeapon(state, item) case PreCheckRefused(:final reason)) {
      _refuse('buy_weapon', weapon, reason);
      return;
    }
    await _order('buy_weapon', weapon, BuyWeapon(weapon: weapon));
  }

  void _refuse(String name, String item, PreCheckRefusal reason) {
    _log.warning('order $name not sent: ${reason.code}');
    emit(
      state.copyWith(
        notice: () =>
            PurchaseNotice(order: name, item: item, refusal: reason.code),
      ),
    );
  }

  Future<void> _order(String name, String item, Order order) async {
    final refusal = await sendOrder(_log, _repository, name, order);
    if (isClosed) return;
    emit(
      state.copyWith(
        notice: () => PurchaseNotice(order: name, item: item, refusal: refusal),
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
