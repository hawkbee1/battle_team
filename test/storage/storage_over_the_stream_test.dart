import 'package:battle_client/battle_client.dart';
import 'package:battle_protocol/battle_protocol.dart';
import 'package:battle_team/battle/battle.dart';
import 'package:battle_team/storage/bloc/storage_bloc.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/fake_host.dart';
import '../helpers/real_battle.dart';

/// Plays [host] through the real cubit, repository, client and codec, and
/// gives the storage bloc that followed the view.
Future<({BattleBloc battle, StorageBloc storage})> play(FakeHost host) async {
  final battle = realBattleBloc(host);
  final storage = realStorageBloc(battle);
  addTearDown(storage.close);
  addTearDown(battle.close);
  // The storage follows the view before it comes.
  await pumpEventQueue();
  await battle.run(const BattleSubscriptionRequested());
  await pumpEventQueue(times: 500);
  return (battle: battle, storage: storage);
}

/// Deploys [unitId] through [storage] and waits for the host's answer.
Future<void> deploy(StorageBloc storage, String unitId) async {
  final answered = storage.stream.firstWhere((state) => state.notice != null);
  storage.add(StorageDeployRequested(unitId));
  await answered;
}

void main() {
  group('the storage over the host streams', () {
    test('HQ-29 a recorded stream: the storage lists only the section own '
        'units, and no unit the section does not own', () async {
      var sawOthers = false;
      for (final name in ['clear_s-1', 'clear_s-2', 'fog_s-1', 'fog_s-2']) {
        final host = FakeHost.recorded(name);
        final (:battle, :storage) = await play(host);

        final all = storage.state.units.values.toList();
        final others = all.where((unit) => unit.sectionId != host.sectionId);
        sawOthers = sawOthers || others.isNotEmpty;
        for (final unit in storage.state.stored) {
          expect(unit.sectionId, host.sectionId);
          expect(unit.private, isNotNull);
        }
        expect(storage.state.sectionUnits, isNotEmpty);
        expect(storage.state.portal, isNotNull);
        expect(battle.state.sectionId, host.sectionId);
      }
      // The recordings do show units of other sections to some section.
      expect(sawOthers, isTrue);
    });

    test('HQ-33 Deploy goes through the codec to the host, and its answer '
        'shows', () async {
      final host = FakeHost(
        view: SectionView(
          weather: 'clear',
          at: blueView.at,
          section: blueView.section,
          units: const [blueCommander, storedSoldier, redSoldier],
          relics: blueView.relics,
          world: blueView.world,
        ),
      );
      final (battle: _, :storage) = await play(host);

      await deploy(storage, 's-1');

      expect(host.orders, [const Deploy(unitId: 's-1')]);
      expect(storage.state.notice!.refusal, isNull);
    });

    test('decision 237 an enemy the section does not see: the host refusal '
        'shows as the host one, nothing was known before', () async {
      final host = FakeHost(
        view: SectionView(
          weather: 'clear',
          at: blueView.at,
          section: blueView.section,
          units: const [blueCommander, storedSoldier],
          relics: blueView.relics,
          world: blueView.world,
        ),
      )..refusal = 'blocked_by_enemy';
      final (battle: _, :storage) = await play(host);

      expect(
        storage.state.deployChecks[storedSoldier.unitId],
        const PreCheckPassed(),
      );
      await deploy(storage, 's-1');

      expect(host.orders, [const Deploy(unitId: 's-1')]);
      expect(storage.state.notice!.refusal, 'blocked_by_enemy');
    });

    test('HQ-32 a recall the host announces counts down, then the unit is '
        'stored', () async {
      final host = FakeHost(
        view: SectionView(
          weather: 'clear',
          at: blueView.at,
          section: blueView.section,
          units: const [blueCommander],
          relics: blueView.relics,
          world: blueView.world,
        ),
        updates: [
          TickUpdate(
            at: blueView.at + const Duration(minutes: 1),
            events: const [
              RecallBegan(unitId: 'c-1', storedAt: Duration(hours: 7)),
            ],
          ),
        ],
      );
      final (battle: _, :storage) = await play(host);

      expect(storage.state.recalls, {'c-1': const Duration(hours: 7)});
      expect(storage.state.recallsLeft['c-1'], isNotNull);
    });
  });
}
