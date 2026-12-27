import 'package:appwrite_api_client/appwrite_api_client.dart';
import 'package:battle_client/battle_client.dart';
import 'package:battle_team/battle/data/appwrite_battle_client.dart';
import 'package:battle_team/battle/data/battle_locator.dart';
import 'package:battle_team/battle/data/battle_repository.dart';
import 'package:battle_team/battle/data/battle_settings.dart';

/// {@template battle_repository_factory}
/// Makes the [BattleRepository] of a battle over its client (Factory). A
/// repository serves one session, so each battle an account enters, and each
/// sign-in after a log-out, gets its own. The client is
/// `appwriteBattleClient`'s unless [clientFor] is given.
/// {@endtemplate}
class BattleRepositoryFactory {
  /// {@macro battle_repository_factory}
  const new({
    required this.apiClient,
    required this.endpoint,
    required this.projectId,
    this.clientFor,
  });

  /// The Appwrite client the account is signed in with.
  final AppwriteApiClient apiClient;

  /// The Appwrite API, `…/v1`.
  final String endpoint;

  /// The Appwrite project.
  final String projectId;

  /// Makes the client of a battle; null: `appwriteBattleClient`.
  final BattleClient Function(BattleSettings settings)? clientFor;

  /// The repository of [assignment], not started.
  BattleRepository create(BattleAssignment assignment) {
    final settings = BattleSettings(
      endpoint: endpoint,
      projectId: projectId,
      battleId: assignment.battleId,
      mapId: assignment.mapId,
    );
    return BattleRepository(
      settings: settings,
      client:
          clientFor?.call(settings) ??
          appwriteBattleClient(settings, apiClient),
    );
  }
}
