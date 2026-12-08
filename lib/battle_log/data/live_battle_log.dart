import 'package:battle_protocol/battle_protocol.dart' show LogReply;
import 'package:battle_stats/battle_stats.dart' show LogLine, decodeLogLines;
import 'package:battle_team/battle_log/data/battle_log_repository.dart';
import 'package:logging/logging.dart';

/// {@template live_battle_log}
/// The log of the player's section while the battle runs (decision 249): the
/// pages the host sends over the socket ([page]), which hold only what the
/// section learned (decisions 234, 237), whose players are named by the
/// backend ([repository]) because the host holds no Users scope. Read again
/// for the lines since.
/// {@endtemplate}
class LiveBattleLog {
  /// {@macro live_battle_log}
  const new({
    required this.battleId,
    required this.sectionId,
    required this.page,
    required this.repository,
  });

  /// The battle.
  final String battleId;

  /// The player's own section.
  final String sectionId;

  /// Asks the host for a page of the log from a line on; null when the
  /// socket is lost.
  final Future<LogReply?> Function(int from) page;

  /// Names the players.
  final BattleLogRepository repository;

  static final _log = Logger('battle_team.LiveBattleLog');

  /// Reads the log so far, every page of it.
  ///
  /// Throws a [BattleLogFailure] when the socket is lost, the host answers
  /// something unreadable, or the names cannot be had.
  Future<SectionLog> read() async {
    final lines = <LogLine>[];
    var from = 0;
    try {
      while (true) {
        final reply = await page(from);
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
    final names = await repository.playerNames(battleId, {
      for (final line in lines) ?line.player,
    });
    // No line, unit or account in the app's logs (decision 237).
    _log.info('live battle log read: ${lines.length} lines');
    return (
      sectionId: sectionId,
      lines: [
        for (final line in lines)
          if (line.player case final player?)
            line.withPlayer(names[player] ?? '')
          else
            line,
      ],
    );
  }
}
