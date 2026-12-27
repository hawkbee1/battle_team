import 'package:battle_team/battle/battle.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../../helpers/fake_host.dart';
import '../../helpers/helpers.dart';

void main() {
  group(BattleRepositoryFactory, () {
    test(
      'M7.12 makes a repository of the battle given, with its map',
      () async {
        final factory = BattleRepositoryFactory(
          apiClient: MockAppwriteApiClient(),
          endpoint: 'http://127.0.0.1:9/v1',
          projectId: 'hawkbee',
        );

        final repository = factory.create((battleId: 'b-1', mapId: 'saint_lo'));
        addTearDown(repository.close);

        expect(repository.mapId, 'saint_lo');
      },
    );

    test('M7.12 makes a repository of its own each time: one serves one '
        'session', () async {
      final factory = BattleRepositoryFactory(
        apiClient: MockAppwriteApiClient(),
        endpoint: 'http://127.0.0.1:9/v1',
        projectId: 'hawkbee',
      );

      final first = factory.create((battleId: 'b-1', mapId: 'm'));
      final second = factory.create((battleId: 'b-1', mapId: 'm'));
      addTearDown(first.close);
      addTearDown(second.close);

      expect(identical(first, second), isFalse);
    });

    test('plays the battle over the client it makes for the '
        "battle's settings", () async {
      final host = FakeHost();
      final apiClient = MockAppwriteApiClient();
      when(apiClient.createJwt).thenAnswer((_) async => 'jwt');
      BattleSettings? asked;
      final factory = BattleRepositoryFactory(
        apiClient: apiClient,
        endpoint: 'http://127.0.0.1:9/v1',
        projectId: 'hawkbee',
        clientFor: (settings) {
          asked = settings;
          return appwriteBattleClient(
            settings,
            apiClient,
            transport: host,
            address: (_) async => Uri.parse('ws://host/v1/socket'),
          );
        },
      );

      final repository = factory.create((battleId: 'b-7', mapId: 'm'))..start();
      addTearDown(repository.close);
      await pumpEventQueue();

      expect(host.sockets, hasLength(1));
      expect(asked?.battleId, equals('b-7'));
      expect(asked?.projectId, equals('hawkbee'));
    });
  });
}
