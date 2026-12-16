import 'package:appwrite_api_client/appwrite_api_client.dart';
import 'package:battle_team/names/model/battle_names.dart';
import 'package:hawkbee_schema/hawkbee_schema.dart';
import 'package:logging/logging.dart';

/// Why names could not be read or given.
enum NamesFailureReason {
  /// The server did not answer.
  unreachable,

  /// The backend refused the name (`bad_name`): it changed since the
  /// dialog checked it, or the dialog let a wrong one through.
  badName,

  /// Anything else.
  other,
}

/// {@template names_failure}
/// Thrown by a [NamesRepository] when it cannot read or give names.
/// {@endtemplate}
class NamesFailure implements Exception {
  /// {@macro names_failure}
  const new(this.reason);

  /// Why.
  final NamesFailureReason reason;

  @override
  String toString() => 'NamesFailure: ${reason.name}';
}

/// {@template names_repository}
/// The names of a battle's sections and units (decisions 260, 261): read
/// for every section of the battle, given by the player to his own.
/// {@endtemplate}
abstract interface class NamesRepository {
  /// The names given in the battle [battleId], both teams.
  ///
  /// Throws a [NamesFailure] when it cannot read them.
  Future<BattleNames> namesOf(String battleId);

  /// Names the section [sectionId], or its unit [unitId] when given,
  /// [name]; an empty [name] gives back the drawn one. Gives the section's
  /// names after it.
  ///
  /// Throws a [NamesFailure] when the name is not given.
  Future<SectionNames> rename({
    required String sectionId,
    required String name,
    String? unitId,
  });
}

/// {@template appwrite_names_repository}
/// The names on Appwrite: read from the battle's row (`bt_battles`, its
/// teams) and its sections' rows (`bt_sections`), both readable by any
/// signed-in account; given through the `bt_names` function, which checks
/// that the section is the caller's.
/// {@endtemplate}
class AppwriteNamesRepository implements NamesRepository {
  /// {@macro appwrite_names_repository}
  const new({required this.apiClient});

  /// The Appwrite client the account is signed in with.
  final AppwriteApiClient apiClient;

  static final _log = Logger('battle_team.AppwriteNamesRepository');

  @override
  Future<BattleNames> namesOf(String battleId) async {
    try {
      final battles = await apiClient.findRows(
        databaseId: AppwriteIds.databaseId,
        tableId: AppwriteIds.battlesTableId,
        equal: {
          r'$id': [battleId],
        },
      );
      final ids = [
        for (final row in battles)
          ...BattleRow.fromData(row.id, row.data).teams.values.expand((t) => t),
      ];
      if (ids.isEmpty) return const BattleNames();
      final sections = await apiClient.findRows(
        databaseId: AppwriteIds.databaseId,
        tableId: AppwriteIds.sectionsTableId,
        equal: {r'$id': ids},
      );
      final rows = [
        for (final row in sections) SectionRow.fromData(row.id, row.data),
      ];
      return BattleNames({
        for (final section in rows)
          section.id: SectionNames(
            name: section.name,
            units: section.unitNames,
          ),
      });
    } on AppwriteRowsFailure catch (failure) {
      _log.warning('names not read: ${failure.kind.name}', failure);
      throw NamesFailure(
        failure.kind == AppwriteFailureKind.unreachable
            ? NamesFailureReason.unreachable
            : NamesFailureReason.other,
      );
    } on FormatException catch (error, stackTrace) {
      _log.severe('names not read: a row is not readable', error, stackTrace);
      throw const NamesFailure(NamesFailureReason.other);
    }
  }

  static NamesFailure _unreadable() {
    _log.severe('rename answered with a body it cannot read');
    return const NamesFailure(NamesFailureReason.other);
  }

  @override
  Future<SectionNames> rename({
    required String sectionId,
    required String name,
    String? unitId,
  }) async {
    final AppwriteExecution answer;
    try {
      answer = await apiClient.execute(
        functionId: AppwriteIds.namesFunctionId,
        body: {'sectionId': sectionId, 'name': name, 'unitId': ?unitId},
      );
    } on AppwriteExecutionFailure catch (failure) {
      _log.warning('rename failed: ${failure.kind.name}', failure);
      throw NamesFailure(
        failure.kind == AppwriteFailureKind.unreachable
            ? NamesFailureReason.unreachable
            : NamesFailureReason.other,
      );
    }
    final body = answer.body;
    if (answer.statusCode == 200) {
      return switch (body) {
        {
          'name': final String? name,
          'unitNames': final Map<String, Object?> units,
        }
            when units.values.every((name) => name is String) =>
          SectionNames(name: name, units: units.cast<String, String>()),
        _ => throw _unreadable(),
      };
    }
    _log.warning('rename refused: ${body['error']}');
    throw NamesFailure(
      body['error'] == 'bad_name'
          ? NamesFailureReason.badName
          : NamesFailureReason.other,
    );
  }
}
