import 'dart:async';

import 'package:battle_protocol/battle_protocol.dart';
import 'package:battle_team/battle/battle.dart';
import 'package:battle_team/fog/bloc/fog_bloc.dart';
import 'package:battle_team/fog/model/fog_model.dart';
import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../../helpers/fog.dart';
import '../../helpers/log_capture.dart';
import '../../helpers/mocks.dart';

UnitView _own(String id, {required int x, int y = 5, double range = 30}) =>
    UnitView(
      unitId: id,
      unitType: 'soldier',
      sectionId: 's-blue',
      team: 'blue',
      hp: 100,
      maxHp: 100,
      position: Position.metres(x * 10 + 5, y * 10 + 5, 0),
      private: UnitPrivate(
        sightRangeM: range,
        place: UnitPlace.deployed,
        ap: const ApView(value: 30, at: Duration.zero, perHour: 1, max: 30),
        morale: 100,
        rounds: 10,
        xpEarned: 0,
        xpUnspent: 0,
      ),
    );

BattleSnapshot _snapshot(
  List<UnitView> units, {
  String? weather = 'clear',
  List<BattleEvent> world = const [],
  int version = 0,
}) => BattleSnapshot(
  units: {for (final unit in units) unit.unitId: unit},
  relics: const [],
  weather: weather,
  world: world,
  worldVersion: version,
);

/// The team's HQ comes with its own state to every section of the team
/// (decision 264), an enemy's with none (decision 237).
BattleSnapshot _withHqs({required bool manages}) => BattleSnapshot(
  units: {
    'hq-blue': UnitView(
      sectionId: null,
      unitId: 'hq-blue',
      unitType: 'hq',
      team: 'blue',
      position: Position.metres(105, 55, 0),
      hp: 200,
      maxHp: 200,
      private: const UnitPrivate(
        sightRangeM: 30,
        place: UnitPlace.deployed,
        ap: ApView(value: 30, at: Duration.zero, perHour: 1, max: 30),
        morale: 100,
        rounds: 0,
        xpEarned: 0,
        xpUnspent: 0,
      ),
    ),
    'hq-red': UnitView(
      sectionId: null,
      unitId: 'hq-red',
      unitType: 'hq',
      team: 'red',
      position: Position.metres(205, 155, 0),
      hp: 200,
      maxHp: 200,
    ),
  },
  relics: const [],
  team: 'blue',
  sectionId: 's-blue',
  weather: 'clear',
  managesHq: manages,
);

void main() {
  group(FogBloc, () {
    late StreamController<BattleSnapshot> snapshots;
    late MockBattleRepository repository;

    setUp(() {
      snapshots = StreamController<BattleSnapshot>.broadcast(sync: true);
      addTearDown(snapshots.close);
      repository = MockBattleRepository();
      when(() => repository.snapshots).thenAnswer((_) => snapshots.stream);
    });

    FogBloc build() => FogBloc(repository: repository, tracker: testTracker());

    /// Follows the view, then hears [views].
    Future<void> follow(FogBloc fog, List<BattleSnapshot> views) async {
      fog.add(const FogSubscriptionRequested());
      await pumpEventQueue();
      views.forEach(snapshots.add);
    }

    group('constructor', () {
      test('M7.9 starts in the dark', () {
        final fog = build();

        expect(fog.state.model.litCount, equals(0));
        expect(fog.state.revision, equals(0));
      });
    });

    group(FogSubscriptionRequested, () {
      blocTest<FogBloc, FogState>(
        'MAP-27 lights what the units of the section see, once the view of '
        'the host came',
        build: build,
        act: (fog) => follow(fog, [
          _snapshot([_own('u-1', x: 10)], weather: null),
          _snapshot([_own('u-1', x: 10)]),
        ]),
        expect: () => [
          isA<FogState>()
              .having((state) => state.revision, 'revision', 1)
              .having((state) => state.model.isLit(10, 5), '10,5', isTrue)
              .having((state) => state.model.isLit(13, 5), '13,5', isTrue)
              .having((state) => state.model.isLit(14, 5), '14,5', isFalse),
        ],
      );

      for (final manages in [false, true]) {
        blocTest<FogBloc, FogState>(
          "HQ-52 decision 264 the team's HQ lights the ground whoever manages "
          'it (manages: $manages), and no other HQ does',
          build: build,
          act: (fog) => follow(fog, [_withHqs(manages: manages)]),
          verify: (fog) {
            expect(fog.state.model.isLit(10, 5), isTrue);
            expect(fog.state.model.isLit(13, 5), isTrue);
            expect(fog.state.model.isLit(20, 15), isFalse);
          },
        );
      }

      blocTest<FogBloc, FogState>(
        'M7.9 says nothing while the ground in sight stays the same (frame '
        'budget, stack decision 4)',
        build: build,
        act: (fog) => follow(fog, [
          _snapshot([_own('u-1', x: 10)]),
          _snapshot([_own('u-1', x: 10)]),
          _snapshot([_own('u-1', x: 10)]),
        ]),
        expect: () => [isA<FogState>()],
      );

      blocTest<FogBloc, FogState>(
        'MAP-33 the ground a unit left is seen once',
        build: build,
        act: (fog) => follow(fog, [
          _snapshot([_own('u-1', x: 5)]),
          _snapshot([_own('u-1', x: 20)]),
        ]),
        verify: (fog) {
          expect(fog.state.model.levelOf(5, 5), equals(FogLevel.seen));
          expect(fog.state.model.levelOf(20, 5), equals(FogLevel.lit));
          expect(fog.state.model.levelOf(12, 5), equals(FogLevel.never));
          expect(fog.state.revision, equals(2));
        },
      );

      blocTest<FogBloc, FogState>(
        'MAP-31 a change of weather lights less',
        build: build,
        act: (fog) => follow(fog, [
          _snapshot([_own('u-1', x: 10)]),
          _snapshot([_own('u-1', x: 10)], weather: 'fog'),
        ]),
        verify: (fog) {
          expect(fog.state.model.isLit(10, 5), isTrue);
          expect(fog.state.model.isLit(11, 5), isTrue);
          expect(fog.state.model.isLit(12, 5), isFalse);
          expect(fog.state.model.levelOf(12, 5), equals(FogLevel.seen));
        },
      );

      test('logs that it follows the view, and never a unit, a cell or the '
          'grid (decision 237)', () async {
        final logs = LogCapture();
        addTearDown(logs.cancel);
        final fog = build();
        addTearDown(fog.close);

        await follow(fog, [
          _snapshot([_own('u-1', x: 10)]),
        ]);

        final text = logs.records.map((record) => record.message).join('\n');
        expect(text, contains('following'));
        expect(text, isNot(contains('u-1')));
        expect(text, isNot(contains('lit')));
      });

      test('stops following the view when it is closed', () async {
        final fog = build();
        await follow(fog, const []);

        await fog.close();

        expect(snapshots.hasListener, isFalse);
      });
    });
  });
}
