import 'package:appwrite_api_client/appwrite_api_client.dart';
import 'package:battle_stats/battle_stats.dart' show LogLine;
import 'package:hawkbee_schema/hawkbee_schema.dart';
import 'package:logging/logging.dart';

/// An ended battle the account had a section in, its map and war.
typedef EndedBattle = ({String battleId, String mapId, String warId});

/// The log of a battle: the account's own section, and the lines, each naming
/// its player (UNIT-32).
typedef SectionLog = ({String sectionId, List<LogLine> lines});

/// Why a battle log could not be shown.
enum BattleLogFailureReason {
  /// The server did not answer.
  unreachable,

  /// The battle has not ended, or its host has not written its logs yet.
  notReady,

  /// The account has no section in that battle.
  notInBattle,

  /// Anything else.
  other,
}

/// {@template battle_log_failure}
/// Thrown by a [BattleLogRepository] when it cannot give what was asked. The
/// screen says it in words.
/// {@endtemplate}
class BattleLogFailure implements Exception {
  /// {@macro battle_log_failure}
  const new(this.reason);

  /// Why it could not.
  final BattleLogFailureReason reason;

  @override
  String toString() => 'BattleLogFailure: ${reason.name}';
}

/// {@template battle_log_repository}
/// The players' battle logs (decisions 83, 143, 249): the ended battles an
/// account had a section in, and the whole log of one of them.
/// {@endtemplate}
abstract interface class BattleLogRepository {
  /// The ended battles [accountId] had a section in.
  ///
  /// Throws a [BattleLogFailure] when it cannot find out.
  Future<List<EndedBattle>> endedBattles(String accountId);

  /// The whole log of the ended battle [battleId], for the signed-in account.
  ///
  /// Throws a [BattleLogFailure] when it cannot give it.
  Future<SectionLog> read(String battleId);

  /// The names of the players of [accounts] in the battle [battleId], for
  /// the lines of its live log (decision 249); an account whose name is not
  /// known is left out. The accounts themselves are never shown (UNIT-32).
  ///
  /// Throws a [BattleLogFailure] when it cannot give them.
  Future<Map<String, String>> playerNames(
    String battleId,
    Set<String> accounts,
  );
}

/// {@template appwrite_battle_log_repository}
/// The battle logs on Appwrite: the ended battles from `bt_battles` and the
/// account's sections (`bt_sections`), both readable by any signed-in account,
/// and a battle's log from the `bt_battle_log` function, which reads the
/// closed bucket for the account and names the players, never their accounts
/// (UNIT-32).
/// {@endtemplate}
class AppwriteBattleLogRepository implements BattleLogRepository {
  /// {@macro appwrite_battle_log_repository}
  const new({required this.apiClient});

  /// The Appwrite client the account is signed in with.
  final AppwriteApiClient apiClient;

  static final _log = Logger('battle_team.AppwriteBattleLogRepository');

  @override
  Future<List<EndedBattle>> endedBattles(String accountId) async {
    try {
      final sections = [
        for (final row in await apiClient.findRows(
          databaseId: AppwriteIds.databaseId,
          tableId: AppwriteIds.sectionsTableId,
          equal: {
            'account_id': [accountId],
          },
        ))
          SectionRow.fromData(row.id, row.data),
      ];
      if (sections.isEmpty) return const [];
      final battles = [
        for (final row in await apiClient.findRows(
          databaseId: AppwriteIds.databaseId,
          tableId: AppwriteIds.battlesTableId,
          equal: {
            'status': [BattleStatus.ended.name],
            'war_id': [for (final section in sections) section.warId],
          },
        ))
          BattleRow.fromData(row.id, row.data),
      ];
      final ended = <EndedBattle>[
        for (final battle in battles)
          if (sections.any(
            (section) =>
                section.warId == battle.warId &&
                battle.teams.values.any((ids) => ids.contains(section.id)),
          ))
            (battleId: battle.id, mapId: battle.mapId, warId: battle.warId),
      ];
      _log.info('ended battles of the account: ${ended.length}');
      return ended;
    } on AppwriteRowsFailure catch (failure) {
      _log.warning('ended battles not found: ${failure.kind.name}', failure);
      throw BattleLogFailure(_reasonOf(failure.kind));
    } on FormatException catch (error, stackTrace) {
      _log.severe('ended battles: a row is not readable', error, stackTrace);
      throw const BattleLogFailure(BattleLogFailureReason.other);
    }
  }

  @override
  Future<SectionLog> read(String battleId) async {
    final AppwriteExecution answer;
    try {
      answer = await apiClient.execute(
        functionId: AppwriteIds.battleLogFunctionId,
        body: {'battle': battleId},
      );
    } on AppwriteExecutionFailure catch (failure) {
      _log.warning('battle log not read: ${failure.kind.name}', failure);
      throw BattleLogFailure(_reasonOf(failure.kind));
    }
    if (answer.statusCode != 200) {
      final code = answer.body['error'];
      _log.warning('battle log refused: $code');
      throw BattleLogFailure(switch (code) {
        'battle_not_ended' ||
        'unknown_battle_log' => BattleLogFailureReason.notReady,
        'not_in_battle' => BattleLogFailureReason.notInBattle,
        _ => BattleLogFailureReason.other,
      });
    }
    try {
      final log = switch (answer.body) {
        {
          'section': final String sectionId,
          'lines': final List<Object?> lines,
        } =>
          (sectionId: sectionId, lines: lines.map(LogLine.fromJson).toList()),
        _ => throw const FormatException('not a battle log'),
      };
      // No line, unit or account in the app's logs (decision 237).
      _log.info('battle log read: ${log.lines.length} lines');
      return log;
    } on FormatException catch (error, stackTrace) {
      _log.severe('battle log not readable', error, stackTrace);
      throw const BattleLogFailure(BattleLogFailureReason.other);
    }
  }

  @override
  Future<Map<String, String>> playerNames(
    String battleId,
    Set<String> accounts,
  ) async {
    if (accounts.isEmpty) return const {};
    final AppwriteExecution answer;
    try {
      answer = await apiClient.execute(
        functionId: AppwriteIds.battleLogFunctionId,
        body: {'battle': battleId, 'names': accounts.toList()},
      );
    } on AppwriteExecutionFailure catch (failure) {
      _log.warning('player names not read: ${failure.kind.name}', failure);
      throw BattleLogFailure(_reasonOf(failure.kind));
    }
    if (answer.statusCode == 200) {
      if (answer.body['names'] case final Map<Object?, Object?> names) {
        return {
          for (final MapEntry(:key, :value) in names.entries)
            if (key is String && value is String) key: value,
        };
      }
    }
    _log.warning('player names refused: ${answer.body['error']}');
    throw const BattleLogFailure(BattleLogFailureReason.other);
  }

  static BattleLogFailureReason _reasonOf(AppwriteFailureKind kind) =>
      kind == AppwriteFailureKind.unreachable
      ? BattleLogFailureReason.unreachable
      : BattleLogFailureReason.other;
}
