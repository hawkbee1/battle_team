import 'dart:async';

import 'package:battle_client/battle_client.dart';
import 'package:battle_protocol/battle_protocol.dart';
import 'package:battle_team/battle/battle.dart';
import 'package:battle_team/battle/data/order_sender.dart';
import 'package:battle_team/storage/bloc/storage_bloc.dart';
import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:logging/logging.dart';
import 'package:mocktail/mocktail.dart';

import '../../helpers/fake_host.dart';
import '../../helpers/helpers.dart';
import '../../helpers/storage_bloc.dart';

/// The blue HQ, a unit its team owns (decision 265): the storage place of
/// its sections (HQ-03).
const _hq = UnitView(
  sectionId: null,
  unitId: 'hq-blue',
  unitType: 'hq',
  team: 'blue',
  position: Position(50500, 5500, 3000),
  hp: 200,
  maxHp: 200,
);

/// A blue rifleman in the field at [metresEast] metres east of the HQ.
UnitView _field(String id, {double metresEast = 5}) => UnitView(
  unitId: id,
  unitType: 'soldier',
  sectionId: 's-blue',
  team: 'blue',
  hp: 100,
  maxHp: 100,
  position: Position(50500 + (metresEast * 100).round(), 5500, 3000),
  weapon: 'rifle',
  private: blueRifleman.private,
);

/// A red soldier [metres] metres east of the HQ.
UnitView _red(String id, double metres) => UnitView(
  unitId: id,
  unitType: 'soldier',
  sectionId: 's-red',
  team: 'red',
  hp: 100,
  maxHp: 100,
  position: Position(50500 + (metres * 100).round(), 5500, 3000),
);

/// The blue commander in storage with no AP left.
const _tiredCommander = UnitView(
  unitId: 'c-1',
  unitType: 'commander',
  sectionId: 's-blue',
  team: 'blue',
  hp: 200,
  maxHp: 200,
  private: UnitPrivate(
    sightRangeM: 60,
    place: UnitPlace.stored,
    ap: ApView(value: 0, at: Duration(hours: 1), perHour: 1, max: 30),
    morale: 100,
    rounds: 10,
    xpEarned: 0,
    xpUnspent: 0,
  ),
);

BattleSnapshot _snapshot(
  List<UnitView> units, {
  SectionPrivate section = const SectionPrivate(
    storagePlaceId: 'hq-blue',
    money: 0,
    xp: 0,
  ),
  Map<String, Duration> recalls = const {},
  List<UnitView> hqs = const [_hq],
}) => BattleSnapshot(
  units: {
    for (final unit in [...units, ...hqs]) unit.unitId: unit,
  },
  relics: const [],
  section: section,
  recalls: recalls,
  team: 'blue',
  sectionId: 's-blue',
);

void main() {
  group(StorageBloc, () {
    setUpAll(registerBattleFallbackValues);

    late MockBattleRepository repository;
    late StreamController<BattleSnapshot> snapshots;
    late LogCapture log;

    setUp(() {
      repository = MockBattleRepository();
      snapshots = StreamController<BattleSnapshot>.broadcast(sync: true);
      log = LogCapture();
      addTearDown(() async {
        await log.cancel();
        await snapshots.close();
      });
    });

    /// Following the test's view.
    StorageBloc build() =>
        storageBloc(snapshots.stream, repository: repository);

    /// Lets the bloc follow the view.
    Future<void> follow() => pumpEventQueue();

    /// The section sees [units] next to its HQ, once the bloc follows.
    Future<void> see(
      List<UnitView> units, {
      SectionPrivate section = const SectionPrivate(
        storagePlaceId: 'hq-blue',
        money: 0,
        xp: 0,
      ),
      Map<String, Duration> recalls = const {},
      List<UnitView> hqs = const [_hq],
    }) async {
      await follow();
      snapshots.add(
        _snapshot(units, section: section, recalls: recalls, hqs: hqs),
      );
    }

    /// Adds [event] and lets it run.
    Future<void> run(StorageBloc storage, StorageEvent event) async {
      storage.add(event);
      await pumpEventQueue();
    }

    test('starts with nothing known', () {
      final storage = build();
      addTearDown(storage.close);

      expect(storage.state.capacity, isNull);
      expect(storage.state.notice, isNull);
    });

    group(StorageTicked, () {
      blocTest<StorageBloc, StorageState>(
        'HQ-35 the lock counts down between the host messages',
        build: build,
        act: (cubit) async {
          await see(
            [storedSoldier],
            section: const SectionPrivate(
              storagePlaceId: 'hq-blue',
              money: 0,
              xp: 0,
              lockedUntil: Duration(hours: 1, seconds: 1),
            ),
          );
          expect(cubit.state.lockRemaining, equals(const Duration(seconds: 1)));
          when(() => repository.battleTime)
              .thenReturn(const Duration(hours: 1, seconds: 1));
          await run(cubit, const StorageTicked());
        },
        verify: (cubit) => expect(cubit.state.lockRemaining, isNull),
      );
    });

    test('M7.6 drops the answer of an order once closed', () async {
      final storage = build();
      await see([storedSoldier]);
      final answer = Completer<String?>();
      when(() => repository.send(any())).thenAnswer((_) => answer.future);

      await run(storage, const StorageDeployRequested('s-1'));
      await storage.close();
      answer.complete(null);
      await pumpEventQueue();

      expect(storage.state.notice, isNull);
    });

    test('M7.6 without a battle time nothing is stored or deployed', () async {
      final other = storageBloc(
        snapshots.stream,
        repository: MockBattleRepository(),
        time: null,
      );
      addTearDown(other.close);
      await see([storedSoldier, _field('u-1')]);

      expect(
        other.state.deployChecks[storedSoldier.unitId],
        equals(const PreCheckRefused(PreCheckRefusal.notStored)),
      );
      expect(
        other.state.storePlans['u-1'],
        equals(const StoreNotPossible(PreCheckRefusal.notOnField)),
      );
      expect(other.state.lockRemaining, isNull);
      expect(other.state.recallsLeft['u-1'], isNull);
    });

    blocTest<StorageBloc, StorageState>(
      'M7.6 follows the section view: portal, lock, prisoners',
      build: build,
      act: (cubit) async {
        await see(
          [storedSoldier],
          section: const SectionPrivate(
            storagePlaceId: 'hq-blue',
            money: 0,
            xp: 0,
            lockedUntil: Duration(hours: 5),
            prisoners: [JoinedUnit(unitId: 'r-9', unitType: 'soldier')],
          ),
          recalls: {'u-1': const Duration(hours: 7)},
        );
      },
      verify: (cubit) {
        expect(cubit.state.sectionId, 's-blue');
        expect(cubit.state.portal, _hq.position);
        expect(cubit.state.lockedUntil, const Duration(hours: 5));
        expect(cubit.state.prisoners, hasLength(1));
        expect(cubit.state.recalls, {'u-1': const Duration(hours: 7)});
        expect(cubit.state.revision, 1);
      },
    );

    blocTest<StorageBloc, StorageState>(
      'UNIT-39 UNIT-40 follows how full the section is: its units on '
      'the field and in storage against what its level allows',
      build: build,
      act: (cubit) async {
        expect(cubit.state.capacity, isNull);

        await see([blueCommander, storedSoldier, redSoldier]);
      },
      verify: (cubit) {
        expect(
          cubit.state.capacity,
          const SectionCapacity(
            active: 1,
            activeMax: 5,
            stored: 1,
            storedMax: 10,
          ),
        );
      },
    );

    blocTest<StorageBloc, StorageState>(
      'UNIT-39 no section state yet, no capacity',
      build: build,
      act: (cubit) async {
        await follow();
        snapshots.add(
          const BattleSnapshot(
            units: {'c-1': blueCommander},
            relics: [],
            team: 'blue',
            sectionId: 's-blue',
          ),
        );
      },
      verify: (cubit) => expect(cubit.state.capacity, isNull),
    );

    blocTest<StorageBloc, StorageState>(
      'M7.6 the portal is its own team HQ, not an enemy one',
      build: build,
      act: (cubit) async {
        await see(
          [storedSoldier],
          hqs: const [
            UnitView(
              sectionId: null,
              unitId: 'hq-red',
              unitType: 'hq',
              team: 'red',
              position: Position(1, 1, 1),
              hp: 1,
              maxHp: 1,
            ),
          ],
        );
        expect(cubit.state.portal, isNull);

        await see([storedSoldier]);
      },
      verify: (cubit) {
        expect(cubit.state.portal, _hq.position);
      },
    );

    blocTest<StorageBloc, StorageState>(
      'HQ-29 the storage view shows only the section own stored units',
      build: build,
      act: (cubit) async {
        const otherStored = UnitView(
          unitId: 'x-1',
          unitType: 'soldier',
          sectionId: 's-green',
          team: 'blue',
          hp: 100,
          maxHp: 100,
        );
        await see([storedSoldier, blueCommander, otherStored, redSoldier]);
      },
      verify: (cubit) {
        expect(cubit.state.stored, [storedSoldier]);
        expect(cubit.state.sectionUnits, [blueCommander, storedSoldier]);
      },
    );

    blocTest<StorageBloc, StorageState>(
      'HQ-33 deploy sends Deploy for a stored unit and shows its cost',
      build: build,
      act: (cubit) async {
        await see([storedSoldier]);
        await run(cubit, const StorageDeployRequested('s-1'));
      },
      expect: () => [
        isA<StorageState>().having(
          (state) => state.deployCosts,
          'deployCosts',
          equals({'s-1': 10.0}),
        ),
        isA<StorageState>().having(
          (state) => state.notice,
          'notice',
          equals(const OrderNotice(order: 'deploy', unitId: 's-1')),
        ),
      ],
      verify: (_) =>
          verify(() => repository.send(const Deploy(unitId: 's-1'))).called(1),
    );

    blocTest<StorageBloc, StorageState>(
      'HQ-33 the commander deploys for no AP, with 0 AP',
      build: build,
      act: (cubit) async {
        await see([_tiredCommander, storedSoldier]);
        await run(cubit, const StorageDeployRequested('c-1'));
      },
      expect: () => [
        isA<StorageState>()
            .having(
              (state) => state.deployCosts,
              'deployCosts',
              equals({'c-1': 0.0, 's-1': 10.0}),
            )
            .having(
              (state) => state.deployChecks['c-1'],
              'the commander deploy check',
              equals(const PreCheckPassed()),
            ),
        isA<StorageState>().having(
          (state) => state.notice,
          'notice',
          equals(const OrderNotice(order: 'deploy', unitId: 'c-1')),
        ),
      ],
      verify: (_) =>
          verify(() => repository.send(const Deploy(unitId: 'c-1'))).called(1),
    );

    blocTest<StorageBloc, StorageState>(
      'HQ-33 COMBAT-06 a unit short of the deploy AP is refused and '
      'nothing is sent',
      build: build,
      act: (cubit) async {
        const tired = UnitView(
          unitId: 's-2',
          unitType: 'soldier',
          sectionId: 's-blue',
          team: 'blue',
          hp: 100,
          maxHp: 100,
          private: UnitPrivate(
            sightRangeM: 60,
            place: UnitPlace.stored,
            ap: ApView(value: 4, at: Duration(hours: 1), perHour: 1, max: 30),
            morale: 100,
            rounds: 10,
            xpEarned: 0,
            xpUnspent: 0,
          ),
        );
        await see([tired]);

        expect(
          cubit.state.deployChecks[tired.unitId],
          const PreCheckRefused(PreCheckRefusal.notEnoughAp),
        );
        await run(cubit, const StorageDeployRequested('s-2'));
      },
      verify: (cubit) {
        verifyNever(() => repository.send(any()));
      },
    );

    blocTest<StorageBloc, StorageState>(
      'HQ-35 a locked section shows the lock and sends nothing',
      build: build,
      act: (cubit) async {
        await see(
          [storedSoldier],
          section: const SectionPrivate(
            storagePlaceId: 'hq-blue',
            money: 0,
            xp: 0,
            lockedUntil: Duration(hours: 25),
          ),
        );

        expect(cubit.state.lockRemaining, const Duration(hours: 24));
        expect(
          cubit.state.deployChecks[storedSoldier.unitId],
          const PreCheckRefused(PreCheckRefusal.sectionLocked),
        );
        await run(cubit, const StorageDeployRequested('s-1'));
      },
      verify: (cubit) {
        verifyNever(() => repository.send(any()));
        expect(
          cubit.state.notice,
          const OrderNotice(
            order: 'deploy',
            unitId: 's-1',
            refusal: 'section_locked',
          ),
        );
        expect(log.records.last.level, Level.WARNING);
        expect(
          log.records.last.message,
          'order deploy not sent: section_locked',
        );
      },
    );

    blocTest<StorageBloc, StorageState>(
      'HQ-35 a lock that ended, or none, is no lock',
      build: build,
      act: (cubit) async {
        await see(
          [storedSoldier],
          section: const SectionPrivate(
            storagePlaceId: 'hq-blue',
            money: 0,
            xp: 0,
            lockedUntil: Duration(minutes: 30),
          ),
        );
        expect(cubit.state.lockRemaining, isNull);

        await see([storedSoldier]);
      },
      verify: (cubit) {
        expect(cubit.state.lockRemaining, isNull);
      },
    );

    blocTest<StorageBloc, StorageState>(
      'HQ-36 an enemy within 20 m shows blocked and sends nothing',
      build: build,
      act: (cubit) async {
        await see([storedSoldier, _red('r-1', 20)]);

        expect(cubit.state.blockRadiusM, 20);
        expect(
          cubit.state.deployChecks[storedSoldier.unitId],
          const PreCheckRefused(PreCheckRefusal.blockedByEnemy),
        );
        await run(cubit, const StorageDeployRequested('s-1'));
      },
      verify: (cubit) {
        verifyNever(() => repository.send(any()));
        expect(cubit.state.notice!.refusal, 'blocked_by_enemy');
      },
    );

    blocTest<StorageBloc, StorageState>(
      'decision 250 no unit deploys while the commander is stored, but '
      'he does',
      build: build,
      act: (cubit) async {
        await see([storedCommander, storedSoldier]);

        expect(
          cubit.state.deployChecks[storedSoldier.unitId],
          const PreCheckRefused(PreCheckRefusal.commanderNotDeployed),
        );
        expect(
          cubit.state.deployChecks[storedCommander.unitId],
          const PreCheckPassed(),
        );
        await run(cubit, const StorageDeployRequested('s-1'));
      },
      verify: (cubit) {
        verifyNever(() => repository.send(any()));
        expect(cubit.state.notice!.refusal, 'commander_not_deployed');
      },
    );

    blocTest<StorageBloc, StorageState>(
      'decision 237 an enemy the section does not see gives no clue, the '
      "host's refusal shows",
      build: build,
      act: (cubit) async {
        await see([storedSoldier, _red('r-far', 400)]);
        when(() => repository.send(any()))
            .thenAnswer((_) async => 'blocked_by_enemy');

        expect(
          cubit.state.deployChecks[storedSoldier.unitId],
          const PreCheckPassed(),
        );
        await run(cubit, const StorageDeployRequested('s-1'));
      },
      verify: (cubit) {
        verify(() => repository.send(const Deploy(unitId: 's-1'))).called(1);
        expect(cubit.state.notice!.refusal, 'blocked_by_enemy');
        expect(
          log.records.last.message,
          'order deploy refused blocked_by_enemy',
        );
      },
    );

    blocTest<StorageBloc, StorageState>(
      'HQ-31 a unit next to its portal is stored at once',
      build: build,
      act: (cubit) async {
        await see([_field('u-1')]);

        expect(cubit.state.storePlans['u-1'], const StoredNow());
        await run(cubit, const StorageStoreRequested('u-1'));
      },
      verify: (cubit) {
        verify(() => repository.send(const Store(unitId: 'u-1'))).called(1);
      },
    );

    blocTest<StorageBloc, StorageState>(
      'HQ-32 a unit farther shows the recall delay and is recalled',
      build: build,
      act: (cubit) async {
        final far = _field('u-1', metresEast: 100);
        await see([far]);

        expect(
          cubit.state.storePlans[far.unitId],
          const RecalledAfter(Duration(hours: 6)),
        );
        await run(cubit, const StorageStoreRequested('u-1'));
      },
      verify: (cubit) {
        verify(() => repository.send(const Recall(unitId: 'u-1'))).called(1);
        expect(
          cubit.state.notice,
          const OrderNotice(order: 'recall', unitId: 'u-1'),
        );
      },
    );

    blocTest<StorageBloc, StorageState>(
      'HQ-32 a recall that runs shows its remaining time and is not '
      'ordered again',
      build: build,
      act: (cubit) async {
        final far = _field('u-1', metresEast: 100);
        await see([far], recalls: {'u-1': const Duration(hours: 4)});

        expect(cubit.state.recallsLeft['u-1'], const Duration(hours: 3));
        expect(
          cubit.state.storePlans[far.unitId],
          const StoreNotPossible(PreCheckRefusal.alreadyRecalled),
        );
        await run(cubit, const StorageStoreRequested('u-1'));
      },
      verify: (cubit) {
        verifyNever(() => repository.send(any()));
        expect(cubit.state.notice!.refusal, 'already_recalled');
      },
    );

    blocTest<StorageBloc, StorageState>(
      'HQ-32 no recall, or an ended one, has no remaining time',
      build: build,
      act: (cubit) async {
        await see(
          [_field('u-1')],
          recalls: {'u-2': const Duration(minutes: 30)},
        );
      },
      verify: (cubit) {
        expect(cubit.state.recallsLeft['u-1'], isNull);
        expect(cubit.state.recallsLeft['u-2'], isNull);
      },
    );

    blocTest<StorageBloc, StorageState>(
      'M7.6 orders for a unit that is not the section own do nothing',
      build: build,
      act: (cubit) async {
        await see([storedSoldier, redSoldier]);

        await run(cubit, const StorageDeployRequested('r-1'));
        await run(cubit, const StorageDeployRequested('nobody'));
        await run(cubit, const StorageStoreRequested('r-1'));
        await run(cubit, const StorageStoreRequested('nobody'));
      },
      verify: (cubit) {
        verifyNever(() => repository.send(any()));
        expect(cubit.state.notice, isNull);
      },
    );

    blocTest<StorageBloc, StorageState>(
      'M7.6 a unit not on the field is not stored',
      build: build,
      act: (cubit) async {
        await see([storedSoldier]);

        await run(cubit, const StorageStoreRequested('s-1'));
      },
      verify: (cubit) {
        verifyNever(() => repository.send(any()));
        expect(cubit.state.notice!.refusal, 'not_on_field');
      },
    );

    blocTest<StorageBloc, StorageState>(
      'M7.6 a deploy of a unit that is not stored is not sent',
      build: build,
      act: (cubit) async {
        await see([_field('u-1')]);

        await run(cubit, const StorageDeployRequested('u-1'));
      },
      verify: (cubit) {
        verifyNever(() => repository.send(any()));
        expect(cubit.state.notice!.refusal, 'not_stored');
      },
    );

    blocTest<StorageBloc, StorageState>(
      'M7.6 says when an order could not go out',
      build: build,
      act: (cubit) async {
        await see([storedSoldier]);
        when(() => repository.send(any())).thenThrow(StateError('stopped'));

        await run(cubit, const StorageDeployRequested('s-1'));
      },
      verify: (cubit) {
        expect(cubit.state.notice!.refusal, equals(notSent));
        expect(log.records.last.level, Level.SEVERE);
        expect(log.records.last.message, 'order deploy failed');
      },
    );

    blocTest<StorageBloc, StorageState>(
      'M7.6 the AP of a unit comes from the repository, only for its own',
      build: build,
      act: (cubit) async {
        await see([storedSoldier, redSoldier]);
      },
      verify: (cubit) {
        expect(cubit.state.ap[storedSoldier.unitId], 30);
        expect(cubit.state.ap[redSoldier.unitId], isNull);
      },
    );

    blocTest<StorageBloc, StorageState>(
      'decision 237 the log names no unit',
      build: build,
      act: (cubit) async {
        await see([storedSoldier, _red('r-1', 20)]);

        await run(cubit, const StorageDeployRequested('s-1'));
        await see([storedSoldier]);
        await run(cubit, const StorageDeployRequested('s-1'));
      },
      verify: (cubit) {
        expect(log.texts, isNotEmpty);
        for (final text in log.texts) {
          expect(text, isNot(contains('s-1')));
          expect(text, isNot(contains('r-1')));
        }
      },
    );
  });
}
