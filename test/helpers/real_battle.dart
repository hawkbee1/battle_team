import 'dart:math';

import 'package:battle_client/battle_client.dart';
import 'package:battle_protocol/battle_protocol.dart';
import 'package:battle_team/alerts/bloc/alerts_bloc.dart';
import 'package:battle_team/battle/battle.dart';
import 'package:battle_team/battle/effects/bloc/battle_effects_bloc.dart';
import 'package:battle_team/battle/orders/aim_hint.dart';
import 'package:battle_team/battle/orders/place_menu.dart';
import 'package:battle_team/fog/bloc/fog_bloc.dart';
import 'package:battle_team/fog/model/fog_tracker.dart';
import 'package:battle_team/storage/bloc/storage_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import 'battle_driver.dart';
import 'fake_host.dart';
import 'fog.dart';
import 'mocks.dart';
import 'pre_check.dart';

export 'battle_driver.dart';

/// A bloc over the real repository, client and codec, with [host] for the
/// battle's host: what the app does, minus the network. The caller starts it
/// and closes it; the repository closes at the end of the test, as its
/// provider closes it in the app. A widget test makes it in real time
/// (`tester.runAsync`), and lets each event run there.
BattleBloc realBattleBloc(FakeHost host, {MovePreviewer? previewer}) {
  final apiClient = MockAppwriteApiClient();
  when(apiClient.createJwt).thenAnswer((_) async => 'jwt');
  final repository = BattleRepository(
    settings: const BattleSettings(
      endpoint: 'http://127.0.0.1:9/v1',
      projectId: 'hawkbee',
      battleId: 'b-1',
    ),
    client: appwriteBattleClient(
      const BattleSettings(
        endpoint: 'http://127.0.0.1:9/v1',
        projectId: 'hawkbee',
        battleId: 'b-1',
      ),
      apiClient,
      transport: host,
      address: (_) async => Uri.parse('ws://host/v1/socket'),
      random: Random(1),
    ),
  );
  addTearDown(repository.close);
  final battle = BattleBloc(
    repository: repository,
    preCheck: testPreCheck(),
    movePreviewer: previewer,
  );
  _repositories[battle] = repository;
  return battle;
}

final _repositories = Expando<BattleRepository>();

/// The repository [battle] (a `realBattleBloc`) plays on, for the other blocs
/// of the screen and the clock.
BattleRepository repositoryOf(BattleBloc battle) => _repositories[battle]!;

/// The storage bloc over the same repository as [battle]; following the view.
/// Make it, and let its event run, before `battle.start()`.
StorageBloc realStorageBloc(BattleBloc battle) =>
    StorageBloc(repository: repositoryOf(battle), preCheck: testPreCheck())
      ..add(const StorageSubscriptionRequested());

/// The fog cubit over the same repository as [battle], on [tracker] (a flat
/// map by default); started. Call it before `battle.start()`.
FogBloc realFogBloc(BattleBloc battle, {FogTracker? tracker}) =>
    FogBloc(repository: repositoryOf(battle), tracker: tracker ?? testTracker())
      ..add(const FogSubscriptionRequested());

/// The alerts cubit over the same repository as [battle]; started. Call it
/// before `battle.start()`, so that the alerts sent on connecting are heard.
AlertsBloc realAlertsBloc(BattleBloc battle) =>
    AlertsBloc(repository: repositoryOf(battle))
      ..add(const AlertsSubscriptionRequested());

/// What [battle]'s chosen action would cost at [point]: the hint the bloc
/// puts in its state when the pointer is there.
Future<AimHint?> hintAt(BattleBloc battle, AimPoint point) async {
  await battle.run(BattleHovered(point));
  return battle.state.hint;
}

/// What [battle]'s selected unit can do at [place]: the options the bloc
/// puts in its state when the player presses there.
Future<List<PlaceOption>> placeOptionsOf(
  BattleBloc battle,
  Position place, {
  UnitView? unitAt,
  RelicView? relicAt,
}) async {
  await battle.run(
    BattlePlaceMenuOpened(place, unitAt: unitAt, relicAt: relicAt),
  );
  return battle.state.placeOptions;
}

/// The effects bloc over the same repository as [battle], following it. Make
/// it, and let its event run, before `battle` starts.
BattleEffectsBloc realEffectsBloc(BattleBloc battle) =>
    BattleEffectsBloc(repository: repositoryOf(battle))
      ..add(const BattleEffectsSubscriptionRequested());
