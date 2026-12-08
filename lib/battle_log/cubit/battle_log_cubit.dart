import 'package:battle_team/battle_log/data/battle_log_repository.dart';
import 'package:battle_team/battle_log/model/log_column.dart';
import 'package:bloc/bloc.dart';
import 'package:equatable/equatable.dart';
import 'package:logging/logging.dart';

part 'battle_log_state.dart';

/// {@template battle_log_cubit}
/// A battle log, whole once the battle has ended, or the section's so far
/// while it runs (decision 249): [load] reads it, again after a failure, for
/// example before the host has written it, or for the lines since. [filter]
/// and [sortBy] set which lines the player sees and in what order (M7.19).
/// The lines stay in the state only: no line, unit or player goes to the
/// app's logs (decision 237).
/// {@endtemplate}
class BattleLogCubit extends Cubit<BattleLogState> {
  /// {@macro battle_log_cubit}
  new({required this._read}) : super(const BattleLogLoading());

  final Future<SectionLog> Function() _read;

  static final _log = Logger('battle_team.BattleLogCubit');

  /// Reads the log, again when it was read: the filter and the order stay.
  Future<void> load() async {
    final before = state;
    emit(const BattleLogLoading());
    try {
      final log = await _read();
      emit(switch (before) {
        BattleLogLoaded(:final query, :final column, :final ascending) =>
          BattleLogLoaded(
            log,
            query: query,
            column: column,
            ascending: ascending,
          ),
        _ => BattleLogLoaded(log),
      });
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
