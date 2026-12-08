import 'dart:math';

import 'package:battle_client/battle_client.dart';
import 'package:battle_protocol/battle_protocol.dart';
import 'package:battle_team/alerts/cubit/alerts_cubit.dart';
import 'package:battle_team/battle/battle.dart';
import 'package:battle_team/battle/orders/aim_hint.dart';
import 'package:battle_team/battle/orders/place_menu.dart';
import 'package:battle_team/fog/cubit/fog_cubit.dart';
import 'package:battle_team/fog/model/fog_tracker.dart';
import 'package:battle_team/storage/cubit/storage_cubit.dart';
import 'package:mocktail/mocktail.dart';

import 'fake_host.dart';
import 'fog.dart';
import 'mocks.dart';
import 'pre_check.dart';

/// A cubit over the real repository, client and codec, with [host] for the
/// battle's host: what the app does, minus the network. The caller starts it
/// and closes it.
BattleCubit realCubit(FakeHost host, {MovePreviewer? previewer}) {
  final apiClient = MockAppwriteApiClient();
  when(apiClient.createJwt).thenAnswer((_) async => 'jwt');
  final repository = BattleRepository(
    settings: const BattleSettings(
      endpoint: 'http://127.0.0.1:9/v1',
      projectId: 'hawkbee',
      battleId: 'b-1',
    ),
    apiClient: apiClient,
    transport: host,
    address: (_) async => Uri.parse('ws://host/v1/socket'),
    random: Random(1),
  );
  final cubit = BattleCubit(
    repository: repository,
    preCheck: testPreCheck(),
    movePreviewer: previewer,
  );
  _repositories[cubit] = repository;
  return cubit;
}

final _repositories = Expando<BattleRepository>();

/// The repository [battle] (a `realCubit`) plays on, for the other cubits of
/// the screen and the clock.
BattleRepository repositoryOf(BattleCubit battle) => _repositories[battle]!;

/// The storage cubit over the same repository as [battle]; started, so that it
/// follows the view from the first message. Call it before `battle.start()`.
StorageCubit realStorageCubit(BattleCubit battle) =>
    StorageCubit(repository: repositoryOf(battle), preCheck: testPreCheck())
      ..start();

/// The fog cubit over the same repository as [battle], on [tracker] (a flat
/// map by default); started. Call it before `battle.start()`.
FogCubit realFogCubit(BattleCubit battle, {FogTracker? tracker}) => FogCubit(
  repository: repositoryOf(battle),
  tracker: tracker ?? testTracker(),
)..start();

/// The alerts cubit over the same repository as [battle]; started. Call it
/// before `battle.start()`, so that the alerts sent on connecting are heard.
AlertsCubit realAlertsCubit(BattleCubit battle) =>
    AlertsCubit(repository: repositoryOf(battle))..start();

/// What [battle]'s chosen action would cost at [point]: the hint the cubit
/// puts in its state when the pointer is there.
AimHint? hintAt(BattleCubit battle, AimPoint point) {
  battle.hover(point);
  return battle.state.hint;
}

/// What [battle]'s selected unit can do at [place]: the options the cubit
/// puts in its state when the player presses there.
List<PlaceOption> placeOptionsOf(
  BattleCubit battle,
  Position place, {
  UnitView? unitAt,
  RelicView? relicAt,
}) {
  battle.openPlaceMenu(place, unitAt: unitAt, relicAt: relicAt);
  return battle.state.placeOptions;
}
