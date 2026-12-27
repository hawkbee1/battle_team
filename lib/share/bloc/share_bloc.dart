import 'package:battle_client/battle_client.dart';
import 'package:battle_protocol/battle_protocol.dart';
import 'package:battle_team/battle/data/battle_repository.dart';
import 'package:battle_team/battle/data/order_sender.dart';
import 'package:battle_team/share/model/share_amount.dart';
import 'package:bloc/bloc.dart';
import 'package:equatable/equatable.dart';
import 'package:logging/logging.dart';

export 'package:battle_team/share/model/share_amount.dart';

part 'share_event.dart';
part 'share_state.dart';

/// {@template share_bloc}
/// The share menu (decision 270): the section's commander sends money and
/// units to a commander of his team standing within reach, with the orders
/// `TransferMoney` and `SendUnit`.
///
/// How commanders share (the radius, the fee per level) comes from the
/// host's `Roster`, never from data in the app. A bloc of its own on the
/// same repository as the shop, fed by `repository.snapshots`. It computes
/// no rule (decision 3): the client's pre-check tells each unit's button what
/// the host will refuse (a unit that never goes, the reach, the money), and
/// an order it expects refused is not sent. The receiver's room and level
/// are the host's to refuse (ECO-25, UNIT-47).
///
/// It logs on `battle_team.ShareBloc`: each order and its answer. Never a
/// unit or a position (decision 237).
/// {@endtemplate}
class ShareBloc extends Bloc<ShareEvent, ShareState> {
  /// {@macro share_bloc}
  new({required this._repository, required this._preCheck})
    : super(const ShareState()) {
    on<ShareSubscriptionRequested>(_onSubscriptionRequested);
    on<ShareOpened>(_onOpened);
    on<ShareAmountChanged>(_onAmountChanged);
    on<ShareUnitSendRequested>(_onUnitSendRequested);
    on<ShareMoneySendRequested>(_onMoneySendRequested);
  }

  /// Where the battle's data comes from, the battle cubit's own.
  final BattleRepository _repository;

  /// What the client expects the host to refuse (stack decision 8).
  final OrderPreCheck _preCheck;

  static final _log = Logger('battle_team.ShareBloc');

  Future<void> _onSubscriptionRequested(
    ShareSubscriptionRequested event,
    Emitter<ShareState> emit,
  ) => emit.onEach(
    _repository.snapshots,
    onData: (snapshot) => _emitChecked(
      state.copyWith(
        sharing: () => snapshot.roster?.sharing ?? state.sharing,
        section: snapshot.section,
        units: snapshot.units,
        sectionId: snapshot.sectionId,
      ),
      emit,
    ),
  );

  void _onOpened(ShareOpened event, Emitter<ShareState> emit) => _emitChecked(
    state.copyWith(
      receiverId: () => event.receiverId,
      notice: () => null,
      amount: const ShareAmount.pure(),
    ),
    emit,
  );

  void _onAmountChanged(ShareAmountChanged event, Emitter<ShareState> emit) =>
      emit(state.copyWith(amount: ShareAmount.dirty(event.value)));

  /// Emits [next] with what the client expects of sending each own unit,
  /// and what it costs.
  void _emitChecked(ShareState next, Emitter<ShareState> emit) {
    final sharing = next.sharing;
    final units = next.candidates(_leads);
    emit(
      next.copyWith(
        unitChecks: {
          for (final unit in units) unit.unitId: _checkUnit(next, unit),
        },
        fees: {
          if (sharing != null)
            for (final unit in units)
              unit.unitId: _preCheck.sendFee(unit, sharing),
        },
      ),
    );
  }

  /// Whether [unit]'s type leads its section: the commander, who is never
  /// sent and stands for his section (decisions 250, 270).
  bool _leads(UnitView unit) =>
      _preCheck.units.unitTypes[unit.unitType]?.life.leadsSection ?? false;

  UnitView? _own(ShareState share) => share.ownUnits.where(_leads).firstOrNull;

  /// What the client expects of sending [unit] in [share] (ECO-23, ECO-24).
  /// Before the host's roster or the receiver it expects nothing: the host
  /// decides.
  PreChecked _checkUnit(ShareState share, UnitView unit) {
    final (section, sharing, receiver) = (
      share.section,
      share.sharing,
      share.receiver,
    );
    if (section == null || sharing == null || receiver == null) {
      return const PreCheckPassed();
    }
    return _preCheck.sendUnit(
      unit: unit,
      own: _own(share),
      receiver: receiver,
      sharing: sharing,
      section: section,
      owned: share.ownUnits,
    );
  }

  /// Sends the section's unit to the receiver (ECO-23).
  Future<void> _onUnitSendRequested(
    ShareUnitSendRequested event,
    Emitter<ShareState> emit,
  ) async {
    final unitId = event.unitId;
    final receiver = state.receiver;
    final unit = state.units[unitId];
    if (receiver == null || unit == null) return;
    if (_checkUnit(state, unit) case PreCheckRefused(:final reason)) {
      _refuse('send_unit', unitId, reason, emit);
      return;
    }
    await _order(
      'send_unit',
      unitId,
      SendUnit(unitId: unitId, toSectionId: receiver.sectionId!),
      emit,
    );
  }

  /// Sends the amount typed to the receiver's section (ECO-08); the fee
  /// comes out of it (ECO-19). Nothing goes while the amount is not valid.
  Future<void> _onMoneySendRequested(
    ShareMoneySendRequested event,
    Emitter<ShareState> emit,
  ) async {
    final receiver = state.receiver;
    final section = state.section;
    final sharing = state.sharing;
    if (receiver == null || section == null || sharing == null) return;
    if (!state.amount.isValid) return;
    final amount = state.amount.amount;
    final check = _preCheck.transferMoney(
      amount: amount,
      own: _own(state),
      receiver: receiver,
      sharing: sharing,
      section: section,
    );
    if (check case PreCheckRefused(:final reason)) {
      _refuse('transfer_money', '$amount', reason, emit);
      return;
    }
    await _order(
      'transfer_money',
      '$amount',
      TransferMoney(toSectionId: receiver.sectionId!, amount: amount),
      emit,
    );
  }

  void _refuse(
    String name,
    String item,
    PreCheckRefusal reason,
    Emitter<ShareState> emit,
  ) {
    _log.warning('order $name not sent: ${reason.code}');
    emit(
      state.copyWith(
        notice: () =>
            ShareNotice(order: name, item: item, refusal: reason.code),
      ),
    );
  }

  Future<void> _order(
    String name,
    String item,
    Order order,
    Emitter<ShareState> emit,
  ) async {
    final refusal = await sendOrder(_log, _repository, name, order);
    emit(
      state.copyWith(
        notice: () => ShareNotice(order: name, item: item, refusal: refusal),
      ),
    );
  }
}
