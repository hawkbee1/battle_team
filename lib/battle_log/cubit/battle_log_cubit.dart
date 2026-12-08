import 'package:battle_team/battle_log/data/battle_log_repository.dart';
import 'package:battle_team/battle_log/model/log_column.dart';
import 'package:bloc/bloc.dart';
import 'package:equatable/equatable.dart';
import 'package:logging/logging.dart';

part 'battle_log_state.dart';

/// {@template battle_log_cubit}
/// The account's own section's log of one ended battle (M7.18): [load] reads
/// it, again after a failure, for example before the host has written it.
/// [filter] and [sortBy] set which lines the player sees and in what order
/// (M7.19).
/// The lines stay in the state only: no line, unit or player goes to the
/// app's logs (decision 237).
/// {@endtemplate}
class BattleLogCubit extends Cubit<BattleLogState> {
  /// {@macro battle_log_cubit}
  new({required this._repository, required this.battleId})
    : super(const BattleLogLoading());

  final BattleLogRepository _repository;

  /// The battle.
  final String battleId;

  static final _log = Logger('battle_team.BattleLogCubit');

  /// Reads the log.
  Future<void> load() async {
    emit(const BattleLogLoading());
    try {
      emit(BattleLogLoaded(await _repository.read(battleId)));
    } on BattleLogFailure catch (failure) {
      _log.warning('battle log not shown: ${failure.reason.name}');
      emit(BattleLogFailed(failure.reason));
    }
  }

  /// Shows only the lines that hold every word of [query].
  void filter(String query) {
    if (state case final BattleLogLoaded loaded) {
      emit(
        BattleLogLoaded(
          loaded.log,
          query: query,
          column: loaded.column,
          ascending: loaded.ascending,
        ),
      );
    }
  }

  /// Orders the lines by [column]: ascending, or the other way round when
  /// they already are by it.
  void sortBy(LogColumn column) {
    if (state case final BattleLogLoaded loaded) {
      emit(
        BattleLogLoaded(
          loaded.log,
          query: loaded.query,
          column: column,
          ascending: column != loaded.column || !loaded.ascending,
        ),
      );
    }
  }
}
