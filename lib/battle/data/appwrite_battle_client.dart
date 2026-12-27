import 'dart:math' as math;

import 'package:appwrite_api_client/appwrite_api_client.dart';
import 'package:battle_client/battle_client.dart';
import 'package:battle_team/battle/data/battle_settings.dart';

/// The client of the battle of [settings] (Adapter over `battle_client` and
/// `appwrite_api_client`): it finds the battle's host with a fresh JWT of the
/// account [apiClient] is signed in with, each time it connects.
///
/// [transport], [address], [clock] and [random] are the ports of the client;
/// tests replace them. By default the host's address comes from Appwrite's
/// `bt_battle_host` function.
BattleClient appwriteBattleClient(
  BattleSettings settings,
  AppwriteApiClient apiClient, {
  Transport transport = const WebSocketTransport(),
  Future<Uri> Function(Credential credential)? address,
  Clock clock = const SystemClock(),
  math.Random? random,
}) => BattleClient(
  battleId: settings.battleId,
  transport: transport,
  address: address ?? _hostAddress(settings),
  credential: () async => Credential.jwt(await apiClient.createJwt()),
  clock: clock,
  random: random ?? math.Random.secure(),
);

Future<Uri> Function(Credential credential) _hostAddress(
  BattleSettings settings,
) {
  final finder = AppwriteHostFinder(
    endpoint: Uri.parse(settings.endpoint),
    project: settings.projectId,
  );
  return (credential) => finder.socketOf(settings.battleId, credential);
}
