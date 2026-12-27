import 'package:battle_stats/battle_stats.dart' show LogLine, decodeLogLines;
import 'package:battle_team/battle/data/battle_repository.dart';
import 'package:battle_team/battle_log/data/battle_log_repository.dart';
import 'package:battle_team/battle_log/model/log_column.dart';
import 'package:bloc/bloc.dart';
import 'package:equatable/equatable.dart';
import 'package:logging/logging.dart';

part 'battle_log_state.dart';

/// The battle that still runs, whose log is read live: its repository, which
/// asks the host for the pages, and the player's own section.
typedef LiveLog = ({BattleRepository battle, String sectionId});

/// {@template battle_log_cubit}
/// A battle log, whole once the battle has ended, or the section's so far
/// while it runs (decision 249): [load] reads it, again after a failure, for
/// example before the host has written it, or for the lines since. [filter]
/// and [sortBy] set which lines the player sees and in what order (M7.19).
/// The lines stay in the state only: no line, unit or player goes to the
/// app's logs (decision 237).
///
/// The log of an ended battle comes whole from the [BattleLogRepository]. A
/// log read while the battle runs ([LiveLog]) is the pages the host sends
/// over the socket, which hold only what the section learned (decisions 234,
/// 237), whose players the backend names because the host holds no Users
/// scope.
/// {@endtemplate}
class BattleLogCubit extends Cubit<BattleLogState> {
  /// {@macro battle_log_cubit}
  new({required this._logs, required this._battleId, this._live})
    : super(const BattleLogLoading());

  final BattleLogRepository _logs;
  final String _battleId;
  final LiveLog? _live;

  static final _log = Logger('battle_team.BattleLogCubit');

  /// Reads the log, again when it was read: the filter and the order stay.
  Future<void> load() async {
    final before = state;
    emit(const BattleLogLoading());
    try {
      final log = await switch (_live) {
        null => _logs.read(_battleId),
        final live => _readLive(live),
      };
      if (isClosed) return;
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
      if (isClosed) return;
      emit(BattleLogFailed(failure.reason));
    }
  }

  /// Reads the log of [live]'s section so far, every page of it, its players
  /// named.
  ///
  /// Throws a [BattleLogFailure] when the socket is lost, the host answers
  /// something unreadable, or the names cannot be had.
  Future<SectionLog> _readLive(LiveLog live) async {
    final lines = <LogLine>[];
    var from = 0;
    try {
      while (true) {
        final reply = await live.battle.requestLog(from);
        if (reply == null) {
          throw const BattleLogFailure(BattleLogFailureReason.unreachable);
        }
        final got = decodeLogLines(reply.lines);
        lines.addAll(got);
        from = reply.from + got.length;
        if (got.isEmpty || from >= reply.total) break;
      }
    } on FormatException catch (error, stackTrace) {
      _log.severe('live battle log not readable', error, stackTrace);
      throw const BattleLogFailure(BattleLogFailureReason.other);
    }
    final names = await _logs.playerNames(_battleId, {
      for (final line in lines) ?line.player,
    });
    // No line, unit or account in the app's logs (decision 237).
    _log.info('live battle log read: ${lines.length} lines');
    return (
      sectionId: live.sectionId,
      lines: [
        for (final line in lines)
          if (line.player case final player?)
            line.withPlayer(names[player] ?? '')
          else
            line,
      ],
    );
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
