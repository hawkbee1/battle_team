import 'dart:math';

import 'package:battle_client/battle_client.dart';
import 'package:battle_protocol/battle_protocol.dart';
import 'package:battle_team/battle/battle.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../../helpers/fake_host.dart';
import '../../helpers/mocks.dart';

const _settings = BattleSettings(
  endpoint: 'http://127.0.0.1:9/v1',
  projectId: 'hawkbee',
  battleId: 'b-1',
);

void main() {
  group('the battle repository', () {
    setUpAll(registerBattleFallbackValues);

    group(BattleRepository, () {
      late MockAppwriteApiClient apiClient;
      late FakeHost host;
      late List<Credential> credentials;
      late BattleRepository repository;

      BattleRepository repositoryOf({
        Future<Uri> Function(Credential credential)? address,
      }) => BattleRepository(
        settings: _settings,
        client: appwriteBattleClient(
          _settings,
          apiClient,
          transport: host,
          address:
              address ??
              (credential) async {
                credentials.add(credential);
                return Uri.parse('ws://host/v1/socket');
              },
          random: Random(1),
        ),
      );

      /// Starts, and waits for the host's first view.
      Future<BattleSnapshot> play() {
        final first = repository.snapshots.firstWhere(
          (snapshot) => snapshot.units.isNotEmpty,
        );
        repository.start();
        return first.timeout(const Duration(seconds: 5));
      }

      setUp(() {
        apiClient = MockAppwriteApiClient();
        when(apiClient.createJwt).thenAnswer((_) async => 'jwt');
        host = FakeHost();
        credentials = [];
        repository = repositoryOf();
      });

      tearDown(() => repository.close());

      test('M7.1 knows its map', () {
        expect(repository.mapId, 'saint_lo_1km');
      });

      test(
        'M7.1 signs in to the host with a fresh JWT from Appwrite',
        () async {
          await play();

          expect(credentials.single.kind, CredentialKind.jwt);
          expect(credentials.single.secret, 'jwt');
          verify(apiClient.createJwt).called(1);
          expect(host.sockets, hasLength(1));
        },
      );

      test(
        'decision 220 the app sends no EnterBattle: the host logs the player '
        'in on the socket',
        () async {
          await play();
          await pumpEventQueue();

          // The sign-in is all the app said; the host entered the player.
          expect(host.orders, isEmpty);

          expect(
            await repository.send(
              const Move(unitId: 'u-1', to: Position(1, 2, 3)),
            ),
            isNull,
          );

          expect(host.orders, [isA<Move>()]);
          expect(host.orders.whereType<EnterBattle>(), isEmpty);
        },
      );

      test('M7.1 shows the connection as it goes', () async {
        final statuses = <ConnectionStatus>[];
        final subscription = repository.connection.listen(statuses.add);
        addTearDown(subscription.cancel);

        await play();
        await repository.close();
        await pumpEventQueue();

        expect(statuses, [
          ConnectionStatus.connecting,
          ConnectionStatus.connected,
          ConnectionStatus.stopped,
        ]);
      });

      test('M7.1 shows the lost host as lost', () async {
        final statuses = <ConnectionStatus>[];
        final subscription = repository.connection.listen(statuses.add);
        addTearDown(subscription.cancel);
        await play();

        host.sockets.single.deliver(const Goodbye(GoodbyeReason.idle));
        await pumpEventQueue();

        expect(statuses, contains(ConnectionStatus.lost));
      });

      test('M7.1 gives the section view and its seat', () async {
        final snapshot = await play();

        expect(snapshot.units.keys, unorderedEquals(['c-1', 'r-1', 'hq-blue']));
        expect(snapshot.relics.single.relicId, 'relic-1');
        expect(snapshot.team, 'blue');
        expect(snapshot.sectionId, 's-blue');
        expect(
          snapshot,
          BattleSnapshot(
            units: const {
              'c-1': blueCommander,
              'r-1': redSoldier,
              'hq-blue': blueHq,
            },
            relics: blueView.relics,
            section: blueView.section,
            team: 'blue',
            sectionId: 's-blue',
            weather: 'clear',
            worldVersion: 1,
            at: snapshot.at,
          ),
        );
        // The moment of the view: the host's time of the message, plus the
        // wall time since it came.
        expect(
          snapshot.at,
          allOf(
            greaterThanOrEqualTo(blueView.at),
            lessThan(blueView.at + const Duration(seconds: 5)),
          ),
        );
      });

      test('HQ-05 says the player manages the HQ only when the host names '
          'his account', () async {
        expect((await play()).managesHq, isFalse);
        await repository.close();

        host = FakeHost(manager: 'bt-blue');
        repository = repositoryOf();
        final managing = repository.snapshots.firstWhere(
          (snapshot) => snapshot.managesHq,
        );
        repository.start();
        expect(await managing.timeout(const Duration(seconds: 5)), isNotNull);
        await repository.close();

        host = FakeHost(manager: 'bt-red');
        repository = repositoryOf();
        expect((await play()).managesHq, isFalse);
      });

      test('MAP-31 MAP-08 MAP-49 gives the weather, the delta layer and the '
          'countdown as they change', () async {
        final first = await play();
        expect(first.weather, 'clear');
        expect(first.hold, isNull);

        final next = repository.snapshots.first;
        host.sockets.single.deliver(
          TickUpdate(
            at: blueView.at + const Duration(minutes: 1),
            weather: 'fog',
            events: const [
              CraterDug(at: Position(1, 1, 1), radiusM: 2, depthM: 1),
              VictoryHoldStarted(team: 'red', winsAt: Duration(hours: 30)),
            ],
          ),
        );
        final snapshot = await next;

        expect(snapshot.weather, 'fog');
        expect(snapshot.world, hasLength(1));
        expect(snapshot.worldVersion, isNot(first.worldVersion));
        expect(snapshot.hold?.team, 'red');
      });

      test('RELIC-10 decision 233 gives the relic alerts the host sends, also '
          'those it sends on connecting', () async {
        final alerts = <RelicAlert>[];
        final subscription = repository.alerts.listen(alerts.add);
        addTearDown(subscription.cancel);
        await play();

        host.sockets.single.deliver(
          const RelicAlert(
            at: Duration(hours: 2),
            relicId: 'relic-1',
            team: 'red',
          ),
        );
        await pumpEventQueue();

        expect(alerts, [
          const RelicAlert(
            at: Duration(hours: 2),
            relicId: 'relic-1',
            team: 'red',
          ),
        ]);
      });

      test('M7.18 says once the host has ended the battle, and knows the '
          'battle', () async {
        final ended = <void>[];
        final subscription = repository.ended.listen(ended.add);
        addTearDown(subscription.cancel);
        await play();

        host.sockets.single
          ..deliver(const TickUpdate(at: Duration(hours: 2)))
          ..deliver(
            const TickUpdate(
              at: Duration(hours: 3),
              events: [
                BattleEnded(
                  winner: 'red',
                  kind: WinKind.relics,
                  eliminated: [],
                ),
              ],
            ),
          );
        await pumpEventQueue();

        expect(ended, hasLength(1));
        expect(repository.battleId, _settings.battleId);
      });

      test('HQ-32 gives the recalls the host announced', () async {
        final first = await play();
        expect(first.recalls, isEmpty);

        final next = repository.snapshots.first;
        host.sockets.single.deliver(
          TickUpdate(
            at: blueView.at + const Duration(minutes: 1),
            events: const [
              RecallBegan(unitId: 'c-1', storedAt: Duration(hours: 8)),
            ],
          ),
        );

        expect((await next).recalls, {'c-1': const Duration(hours: 8)});
      });

      test('M7.1 shows the battle time and the AP between updates', () async {
        expect(repository.battleTime, isNull);
        expect(repository.apNow(blueCommander.private!.ap), isNull);

        await play();

        expect(repository.battleTime, greaterThanOrEqualTo(blueView.at));
        expect(repository.apNow(blueCommander.private!.ap), closeTo(30, 1e-6));
      });

      test('M7.1 sends an order and gives the host answer', () async {
        await play();
        const order = Move(unitId: 'c-1', to: Position(52000, 9000, 3100));

        expect(await repository.send(order), isNull);
        host.refusal = 'not_enough_ap';
        expect(await repository.send(order), 'not_enough_ap');

        expect(host.orders, [order, order]);
      });

      test(
        'tells the orders it sends, and the ones the host refused',
        () async {
          await play();
          final sent = <Order>[];
          final refused = <Order>[];
          final subscriptions = [
            repository.sentOrders.listen(sent.add),
            repository.refusedOrders.listen(refused.add),
          ];
          addTearDown(() => Future.wait(subscriptions.map((s) => s.cancel())));
          const first = BuyUnit(unitType: 'soldier');
          const second = Deploy(unitId: 'u-1');

          await repository.send(first);
          host.refusal = 'locked';
          await repository.send(second);

          expect(sent, [first, second]);
          expect(refused, [second]);
        },
      );

      test('tells an order that failed to go out as refused', () async {
        final refused = <Order>[];
        final subscription = repository.refusedOrders.listen(refused.add);
        addTearDown(subscription.cancel);
        const order = Deploy(unitId: 'c-1');

        await expectLater(repository.send(order), throwsStateError);

        expect(refused, [order]);
      });

      test(
        'decision 249 asks the host for a page of the section log',
        () async {
          host.logLines = 'lines';
          await play();

          final reply = await repository.requestLog(7);

          expect(reply, const LogReply(from: 7, total: 8, lines: 'lines'));
        },
      );

      test('M7.1 refuses to send before it signed in to the host', () {
        expect(repository.send(const Deploy(unitId: 'c-1')), throwsStateError);
      });

      test('M7.1 gives the last word of a host that stopped it', () async {
        await play();
        expect(repository.stopReason, isNull);

        host.sockets.single.deliver(const Goodbye(GoodbyeReason.battleEnded));
        await repository.connection.firstWhere(
          (status) => status == ConnectionStatus.stopped,
        );

        expect(repository.stopReason, equals(StopReason.battleEnded));
      });

      test('M7.1 gives the code of a refused host address', () async {
        repository = repositoryOf(
          address: (_) async =>
              throw const HostLookupException('not_your_battle', status: 403),
        )..start();
        await repository.connection.firstWhere(
          (status) => status == ConnectionStatus.stopped,
        );

        expect(repository.stopReason, equals(StopReason.noSection));
      });

      test('M7.1 gives no reason for a repository it closed', () async {
        await play();

        await repository.close();

        expect(repository.stopReason, isNull);
      });
    });

    group('$BattleRepository over the real adapters', () {
      test('M7.1 asks Appwrite for the host with a fresh JWT', () async {
        // The test binding answers every HTTP request with 400: a lasting
        // refusal.
        TestWidgetsFlutterBinding.ensureInitialized();
        final apiClient = MockAppwriteApiClient();
        when(apiClient.createJwt).thenAnswer((_) async => 'jwt');
        final repository = BattleRepository(
          settings: _settings,
          client: appwriteBattleClient(_settings, apiClient),
        );
        addTearDown(repository.close);
        final stopped = repository.connection.firstWhere(
          (status) => status == ConnectionStatus.stopped,
        );

        repository.start();
        await stopped;

        expect(repository.stopReason, equals(StopReason.other));
        verify(apiClient.createJwt).called(greaterThanOrEqualTo(1));
      });
    });
  });
}
