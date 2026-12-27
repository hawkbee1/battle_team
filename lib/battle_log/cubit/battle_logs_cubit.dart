import 'package:battle_team/battle_log/data/battle_log_repository.dart';
import 'package:bloc/bloc.dart';
import 'package:equatable/equatable.dart';
import 'package:logging/logging.dart';

part 'battle_logs_state.dart';

/// {@template battle_logs_cubit}
/// The ended battles an account had a section in, whose logs it may read
/// (M7.18): [load] looks for them, again after a failure.
/// {@endtemplate}
class BattleLogsCubit extends Cubit<BattleLogsState> {
  /// {@macro battle_logs_cubit}
  new({required this._repository, required this._accountId})
    : super(const BattleLogsLoading());

  final BattleLogRepository _repository;
  final String _accountId;

  static final _log = Logger('battle_team.BattleLogsCubit');

  /// Looks for the ended battles.
  Future<void> load() async {
    emit(const BattleLogsLoading());
    try {
      final battles = await _repository.endedBattles(_accountId);
      if (isClosed) return;
      emit(BattleLogsListed(battles));
    } on BattleLogFailure catch (failure) {
      _log.warning('ended battles not listed: ${failure.reason.name}');
      if (isClosed) return;
      emit(BattleLogsFailed(failure.reason));
    }
  }
}
