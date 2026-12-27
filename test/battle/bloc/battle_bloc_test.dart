import 'dart:async';

import 'package:battle_protocol/battle_protocol.dart';
import 'package:battle_team/battle/battle.dart';
import 'package:battle_team/battle/data/order_sender.dart';
import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:logging/logging.dart';
import 'package:mocktail/mocktail.dart';

import '../../helpers/fake_host.dart';
import '../../helpers/log_capture.dart';
import '../../helpers/mocks.dart';
import '../../helpers/pre_check.dart';
import '../../helpers/real_battle.dart';

const _snapshot = BattleSnapshot(
  units: {'c-1': blueCommander, 'r-1': redSoldier, 'hq-blue': blueHq},
  relics: [
    RelicView(relicId: 'relic-1', position: Position(20500, 30500, 3000)),
  ],
  team: 'blue',
  sectionId: 's-blue',
);

void main() {
  group('the battle bloc', () {
    setUpAll(registerBattleFallbackValues);

    group(BattleBloc, () {
      late MockBattleRepository repository;
      late StreamController<ConnectionStatus> connection;
      late StreamController<BattleSnapshot> snapshots;
      late BattleBloc cubit;

      setUp(() {
        repository = MockBattleRepository();
        connection = StreamController<ConnectionStatus>.broadcast(sync: true);
        snapshots = StreamController<BattleSnapshot>.broadcast(sync: true);
        when(() => repository.connection).thenAnswer((_) => connection.stream);
        when(() => repository.snapshots).thenAnswer((_) => snapshots.stream);
        when(() => repository.ended).thenAnswer((_) => const Stream.empty());
        when(() => repository.stopReason).thenReturn(null);
        when(repository.start).thenReturn(null);
        when(() => repository.send(any())).thenAnswer((_) async => null);
        when(repository.close).thenAnswer((_) async {});
        cubit = BattleBloc(repository: repository, preCheck: testPreCheck());
      });

      tearDown(() async {
        await cubit.close();
        await connection.close();
        await snapshots.close();
      });

      /// Plays: connected to the host, with the section's view.
      Future<void> play([BattleBloc? into]) async {
        await (into ?? cubit).run(const BattleSubscriptionRequested());
        connection.add(ConnectionStatus.connected);
        snapshots.add(_snapshot);
      }

      /// A bloc of its own, for a `blocTest`.
      BattleBloc build() =>
          BattleBloc(repository: repository, preCheck: testPreCheck());

      test('M7.1 starts connecting, nothing shown', () {
        expect(cubit.state, const BattleState(battleId: 'b-1'));
        expect(cubit.state.status, BattleStatus.connecting);
      });

      blocTest<BattleBloc, BattleState>(
        'M7.1 connects and keeps the section view',
        build: build,
        act: (cubit) async {
          await cubit.run(const BattleSubscriptionRequested());
          connection
            ..add(ConnectionStatus.connecting)
            ..add(ConnectionStatus.connected);
          snapshots.add(_snapshot);
        },
        expect: () => [
          const BattleState(battleId: 'b-1'),
          const BattleState(status: BattleStatus.playing, battleId: 'b-1'),
          const BattleState(
            status: BattleStatus.playing,
            units: {'c-1': blueCommander, 'r-1': redSoldier, 'hq-blue': blueHq},
            relics: [
              RelicView(
                relicId: 'relic-1',
                position: Position(20500, 30500, 3000),
              ),
            ],
            team: 'blue',
            sectionId: 's-blue',
            selectedId: 'c-1',
            revision: 1,
            // The commander's camouflage, from the bundled data (MAP-51).
            camouflage: 10,
            battleId: 'b-1',
          ),
        ],
        verify: (_) {
          verify(repository.start).called(1);
        },
      );

      test('M7.1 keeps the battle time the view is of, which the 3D world '
          'glides the units by', () async {
        await play();
        expect(cubit.state.viewAt, isNull);

        snapshots.add(
          BattleSnapshot(
            units: _snapshot.units,
            relics: _snapshot.relics,
            team: 'blue',
            sectionId: 's-blue',
            at: const Duration(hours: 1),
          ),
        );

        expect(cubit.state.viewAt, const Duration(hours: 1));
      });

      test('MAP-09 keeps the cells of the objects the delta layer says were '
          'destroyed, read again only when the layer changed', () async {
        const destroyed = ObjectDestroyed(
          object: 'building',
          cells: [Cell(4, 5), Cell(5, 5)],
        );
        BattleSnapshot withWorld(List<BattleEvent> world, int version) =>
            BattleSnapshot(
              units: _snapshot.units,
              relics: _snapshot.relics,
              team: 'blue',
              sectionId: 's-blue',
              world: world,
              worldVersion: version,
            );
        await play();
        expect(cubit.state.destroyed, isEmpty);

        snapshots.add(
          withWorld([
            const ObjectDamaged(object: 'building', cells: [Cell(1, 1)], hp: 3),
            destroyed,
          ], 1),
        );
        final cells = cubit.state.destroyed;
        expect(cells, const [Cell(4, 5), Cell(5, 5)]);

        snapshots.add(withWorld([destroyed], 1));
        expect(cubit.state.destroyed, same(cells));
      });

      test('M7.1 shows a lost host, then the host back', () async {
        await play();
        connection.add(ConnectionStatus.lost);
        expect(cubit.state.status, BattleStatus.lost);

        connection.add(ConnectionStatus.connected);
        expect(cubit.state.status, BattleStatus.playing);
      });

      test('M7.1 shows why it stopped', () async {
        await play();
        when(() => repository.stopReason).thenReturn(StopReason.battleEnded);

        connection.add(ConnectionStatus.stopped);

        expect(cubit.state.status, BattleStatus.stopped);
        expect(cubit.state.stopReason, equals(StopReason.battleEnded));
      });

      test('M7.1 shows no reason for a repository closed', () async {
        await play();

        connection.add(ConnectionStatus.stopped);

        expect(cubit.state.status, BattleStatus.stopped);
        expect(cubit.state.stopReason, isNull);
      });

      group('logs', () {
        late LogCapture log;

        setUp(() => log = LogCapture());

        tearDown(() => log.cancel());

        test('M7.3 the connection and an accepted order', () async {
          await play();
          await cubit.run(const BattleUnitSelected('c-1'));
          await cubit.run(const BattleMoveOrdered(Position(52000, 9000, 3100)));

          expect(
            log.lines,
            equals([
              'INFO connection connected',
              'INFO order move sent',
              'INFO order move accepted',
            ]),
          );
          expect(
            log.records.map((record) => record.loggerName).toSet(),
            equals({'battle_team.BattleBloc'}),
          );
        });

        test('M7.3 a refused order as a WARNING with its code', () async {
          await play();
          when(() => repository.send(any()))
              .thenAnswer((_) async => 'not_enough_ap');
          await cubit.run(const BattleUnitSelected('c-1'));

          await cubit.run(const BattleMoveOrdered(Position(0, 0, 0)));

          expect(
            log.records.last,
            isA<LogRecord>()
                .having((record) => record.level, 'level', Level.WARNING)
                .having(
                  (record) => record.message,
                  'message',
                  'order move refused not_enough_ap',
                ),
          );
        });

        test('M7.3 an order that could not go out as SEVERE', () async {
          await play();
          when(() => repository.send(any())).thenThrow(StateError('stopped'));
          await cubit.run(const BattleUnitSelected('c-1'));

          await cubit.run(const BattleMoveOrdered(Position(0, 0, 0)));

          final failed = log.records.last;
          expect(failed.level, Level.SEVERE);
          expect(failed.message, 'order move failed');
          expect(failed.error, isA<StateError>());
          expect(failed.stackTrace, isNotNull);
        });

        test(
          'decision 237 names no unit and no position of the state',
          () async {
            await play();
            await cubit.run(const BattleUnitSelected('c-1'));
            await cubit.run(
              const BattleMoveOrdered(Position(52000, 9000, 3100)),
            );

            for (final text in log.texts) {
              expect(text, isNot(contains('c-1')));
              expect(text, isNot(contains('r-1')));
              expect(text, isNot(contains('52000')));
            }
          },
        );
      });

      group('view from a unit', () {
        /// The blue commander as a later update shows it.
        UnitView commanderWith({
          String id = 'c-1',
          String type = 'commander',
          double hp = 200,
          UnitPlace place = UnitPlace.deployed,
          bool onMap = true,
          Position at = const Position(50900, 5900, 3000),
        }) => UnitView(
          unitId: id,
          unitType: type,
          sectionId: 's-blue',
          team: 'blue',
          hp: hp,
          maxHp: 200,
          position: onMap ? at : null,
          private: UnitPrivate(
            sightRangeM: 60,
            place: place,
            ap: blueCommander.private!.ap,
            morale: 100,
            rounds: 10,
            xpEarned: 0,
            xpUnspent: 0,
          ),
        );

        BattleSnapshot withCommander(UnitView? commander) => BattleSnapshot(
          units: {'c-1': ?commander, 'r-1': redSoldier},
          relics: _snapshot.relics,
          team: 'blue',
          sectionId: 's-blue',
        );

        blocTest<BattleBloc, BattleState>(
          'decision 5 first person enters from an own unit and leaves to '
          'top-down',
          build: build,
          act: (cubit) async {
            await play(cubit);
            await cubit.run(const BattleUnitSelected('c-1'));
            await cubit.run(const BattleFirstPersonEntered());
            await cubit.run(const BattleFirstPersonLeft());
          },
          skip: 2,
          expect: () => [
            isA<BattleState>()
                .having(
                  (state) => state.viewMode,
                  'mode',
                  const FirstPersonMode('c-1'),
                )
                .having((state) => state.seenFrom, 'seen from', blueCommander),
            isA<BattleState>()
                .having((state) => state.viewMode, 'mode', const TopDownMode())
                .having((state) => state.seenFrom, 'seen from', isNull),
          ],
        );

        test('selects the commander by default on the first view', () async {
          await play();

          expect(cubit.state.selectedId, 'c-1');
        });

        test('selects the commander by default once, not again', () async {
          await play();
          await cubit.run(const BattleUnitSelected(null));

          snapshots.add(withCommander(commanderWith()));

          expect(cubit.state.selectedId, isNull);
        });

        for (final (name, commander) in [
          ('stored', commanderWith(place: UnitPlace.stored, onMap: false)),
          ('dead', commanderWith(hp: 0)),
          ('off the map', commanderWith(onMap: false)),
        ]) {
          test('selects the commander by default when it is $name', () async {
            await cubit.run(const BattleSubscriptionRequested());
            snapshots.add(withCommander(commander));

            expect(cubit.state.selectedId, 'c-1');
          });
        }

        test('selects nothing by default without a commander', () async {
          await cubit.run(const BattleSubscriptionRequested());
          snapshots.add(withCommander(null));

          expect(cubit.state.selectedId, isNull);
        });

        group('a purchase or a deployment', () {
          late StreamController<Order> sent;
          late StreamController<Order> refused;

          /// The section's soldier [id], stored or deployed.
          UnitView soldier(String id, {UnitPlace place = UnitPlace.deployed}) =>
              commanderWith(
                id: id,
                type: 'soldier',
                place: place,
                onMap: place == UnitPlace.deployed,
              );

          BattleSnapshot seeing(List<UnitView> units) => BattleSnapshot(
            units: {for (final unit in units) unit.unitId: unit},
            relics: _snapshot.relics,
            team: 'blue',
            sectionId: 's-blue',
          );

          setUp(() async {
            sent = StreamController<Order>.broadcast(sync: true);
            refused = StreamController<Order>.broadcast(sync: true);
            when(() => repository.sentOrders).thenAnswer((_) => sent.stream);
            when(() => repository.refusedOrders)
                .thenAnswer((_) => refused.stream);
            await cubit.run(const BattleSubscriptionRequested());
            snapshots.add(
              seeing([
                commanderWith(),
                soldier('s-1', place: UnitPlace.stored),
              ]),
            );
          });

          tearDown(() async {
            await sent.close();
            await refused.close();
          });

          test('selects the stored unit a deployment orders', () {
            expect(cubit.state.selectedId, 'c-1');

            sent.add(const Deploy(unitId: 's-1'));

            expect(cubit.state.selectedId, 's-1');
          });

          test('selects the unit bought once it is in the view', () {
            sent.add(const BuyUnit(unitType: 'soldier'));
            expect(cubit.state.selectedId, 'c-1');

            snapshots.add(
              seeing([
                commanderWith(),
                soldier('s-1', place: UnitPlace.stored),
                soldier('s-2'),
              ]),
            );

            expect(cubit.state.selectedId, 's-2');
          });

          test(
            'selects the unit bought once, not the next that comes',
            () async {
              sent.add(const BuyUnit(unitType: 'soldier'));
              final both = [
                commanderWith(),
                soldier('s-1', place: UnitPlace.stored),
                soldier('s-2'),
              ];
              snapshots.add(seeing(both));
              await cubit.run(const BattleUnitSelected('c-1'));

              snapshots.add(seeing([...both, soldier('s-3')]));

              expect(cubit.state.selectedId, 'c-1');
            },
          );

          test('selects nothing when the purchase was refused', () {
            sent.add(const BuyUnit(unitType: 'soldier'));
            refused.add(const BuyUnit(unitType: 'soldier'));

            snapshots.add(
              seeing([
                commanderWith(),
                soldier('s-1', place: UnitPlace.stored),
                soldier('s-2'),
              ]),
            );

            expect(cubit.state.selectedId, 'c-1');
          });

          test('keeps the selection on orders that bring no unit', () {
            sent.add(const Store(unitId: 'c-1'));

            expect(cubit.state.selectedId, 'c-1');
          });
        });

        test('decision 5 starts and stays in top-down until asked', () async {
          await play();

          expect(cubit.state.viewMode, const TopDownMode());
          await cubit.run(const BattleFirstPersonLeft());
          expect(cubit.state.viewMode, const TopDownMode());
        });

        test('decision 5 cannot enter first person without a unit of the '
            'section on the field', () async {
          await play();
          await cubit.run(const BattleUnitSelected(null));
          await cubit.run(const BattleFirstPersonEntered());
          expect(cubit.state.viewMode, const TopDownMode());

          // A stored unit is selectable but has no eyes on the field.
          snapshots.add(
            BattleSnapshot(
              units: const {'s-1': storedSoldier, 'r-1': redSoldier},
              relics: _snapshot.relics,
              team: 'blue',
              sectionId: 's-blue',
            ),
          );
          await cubit.run(const BattleUnitSelected('s-1'));
          await cubit.run(const BattleFirstPersonEntered());
          expect(cubit.state.selectedId, 's-1');
          expect(cubit.state.viewMode, const TopDownMode());
        });

        for (final (name, commander) in [
          ('is stored', commanderWith(place: UnitPlace.stored, onMap: false)),
          ('is carried', commanderWith(place: UnitPlace.carried)),
          ('dies', commanderWith(hp: 0)),
          ('has no place on the map', commanderWith(onMap: false)),
          ('leaves the section sight', null),
        ]) {
          test('decision 5 first person ends when the unit $name', () async {
            await play();
            await cubit.run(const BattleUnitSelected('c-1'));
            await cubit.run(const BattleFirstPersonEntered());
            expect(cubit.state.viewMode, const FirstPersonMode('c-1'));

            snapshots.add(withCommander(commander));

            expect(cubit.state.viewMode, const TopDownMode());
          });
        }

        test('decision 5 first person goes on while the unit moves and fights, '
            'and the view follows it', () async {
          await play();
          await cubit.run(const BattleUnitSelected('c-1'));
          await cubit.run(const BattleFirstPersonEntered());

          snapshots.add(withCommander(commanderWith(hp: 120)));

          expect(cubit.state.viewMode, const FirstPersonMode('c-1'));
          expect(cubit.state.seenFrom?.hp, 120);
          expect(
            cubit.state.seenFrom?.position,
            const Position(50900, 5900, 3000),
          );
        });

        test('decision 5 first person ends when another unit is selected or '
            'the selection clears, and goes on for the same unit', () async {
          await play();
          snapshots.add(
            BattleSnapshot(
              units: const {
                'c-1': blueCommander,
                's-1': storedSoldier,
                'r-1': redSoldier,
              },
              relics: _snapshot.relics,
              team: 'blue',
              sectionId: 's-blue',
            ),
          );
          await cubit.run(const BattleUnitSelected('c-1'));
          await cubit.run(const BattleFirstPersonEntered());
          await cubit.run(const BattleUnitSelected('c-1'));
          expect(cubit.state.viewMode, const FirstPersonMode('c-1'));

          await cubit.run(const BattleUnitSelected('s-1'));
          expect(cubit.state.viewMode, const TopDownMode());
          expect(cubit.state.selectedId, 's-1');

          await cubit.run(const BattleUnitSelected('c-1'));

          await cubit.run(const BattleFirstPersonEntered());

          await cubit.run(const BattleUnitSelected(null));
          expect(cubit.state.viewMode, const TopDownMode());
          expect(cubit.state.selectedId, isNull);
        });

        test('decision 5 a move order from first person is the same Move '
            'order', () async {
          await play();
          await cubit.run(const BattleUnitSelected('c-1'));
          await cubit.run(const BattleFirstPersonEntered());

          await cubit.run(const BattleMoveOrdered(Position(52000, 9000, 3100)));

          verify(
            () => repository.send(
              const Move(unitId: 'c-1', to: Position(52000, 9000, 3100)),
            ),
          ).called(1);
          expect(cubit.state.viewMode, const FirstPersonMode('c-1'));
          expect(cubit.state.notice?.accepted, isTrue);
        });

        group('logs', () {
          late LogCapture log;

          setUp(() => log = LogCapture());

          tearDown(() => log.cancel());

          test('M7.4 enters, leaves and ends, and names no unit', () async {
            await play();
            log.records.clear();
            await cubit.run(const BattleUnitSelected('c-1'));
            await cubit.run(const BattleFirstPersonEntered());
            await cubit.run(const BattleFirstPersonLeft());
            await cubit.run(const BattleFirstPersonEntered());
            await cubit.run(const BattleUnitSelected(null));
            await cubit.run(const BattleUnitSelected('c-1'));
            await cubit.run(const BattleFirstPersonEntered());
            snapshots.add(withCommander(null));

            expect(
              log.lines,
              equals([
                'INFO first person entered',
                'INFO first person left',
                'INFO first person entered',
                'INFO first person ended: the selection changed',
                'INFO first person entered',
                'INFO first person ended: the unit is gone',
              ]),
            );
            for (final text in log.texts) {
              expect(text, isNot(contains('c-1')));
            }
          });
        });
      });

      test('M7.1 shows the AP between updates', () async {
        when(() => repository.apNow(any())).thenReturn(30);

        await play();

        // Another section's unit has no AP to show.
        // The team's HQ, whose pool the section is told (decision 264), too.
        expect(cubit.state.ap, {'c-1': 30, 'hq-blue': 30});
        verify(() => repository.apNow(blueCommander.private!.ap))
            .called(greaterThan(0));
      });

      test('M7.1 looks at the battle time again at each tick', () async {
        when(() => repository.apNow(any())).thenReturn(30);
        await play();

        when(() => repository.apNow(any())).thenReturn(31);
        await cubit.run(const BattleTicked());

        expect(cubit.state.ap, equals({'c-1': 31, 'hq-blue': 31}));
      });

      // Fake time: `tester.pump` moves the bloc's ticker on.
      testWidgets('M7.1 ticks every second once started', (tester) async {
        when(() => repository.apNow(any())).thenReturn(30);
        final battle = build()..add(const BattleSubscriptionRequested());
        await tester.pump();
        connection.add(ConnectionStatus.connected);
        snapshots.add(_snapshot);
        await tester.pump();

        when(() => repository.apNow(any())).thenReturn(31);
        await tester.pump(const Duration(seconds: 1));

        expect(battle.state.ap, equals({'c-1': 31, 'hq-blue': 31}));
        // Its ticks stop at once; made in fake time, it is not awaited.
        unawaited(battle.close());
      });

      test('M7.1 selects only the units of its section', () async {
        await play();

        await cubit.run(const BattleUnitSelected('c-1'));
        expect(cubit.state.selected, blueCommander);
        await cubit.run(const BattleUnitSelected('r-1'));
        expect(cubit.state.selectedId, isNull);
        await cubit.run(const BattleUnitSelected('c-1'));
        await cubit.run(const BattleUnitSelected('nobody'));
        expect(cubit.state.selectedId, isNull);
      });

      test('M7.1 lists the units of its section, deployed or stored', () async {
        await play();
        snapshots.add(
          const BattleSnapshot(
            units: {
              'r-1': redSoldier,
              's-1': storedSoldier,
              'c-1': blueCommander,
            },
            relics: [],
            team: 'blue',
            sectionId: 's-blue',
          ),
        );

        expect(cubit.state.sectionUnits.map((unit) => unit.unitId), [
          'c-1',
          's-1',
        ]);
        await cubit.run(const BattleUnitSelected('s-1'));
        expect(cubit.state.selectedId, 's-1');
      });

      test(
        'decision 3 moves the selected unit and shows the host answer',
        () async {
          await play();
          const to = Position(52000, 9000, 3100);

          // Nothing is selected: nothing goes out.
          await cubit.run(const BattleUnitSelected(null));
          await cubit.run(const BattleMoveOrdered(to));
          verifyNever(() => repository.send(any()));

          await cubit.run(const BattleUnitSelected('c-1'));
          await cubit.run(const BattleMoveOrdered(to));
          verify(() => repository.send(const Move(unitId: 'c-1', to: to)))
              .called(1);
          expect(
            cubit.state.notice,
            const OrderNotice(order: 'move', unitId: 'c-1'),
          );
          expect(cubit.state.notice!.accepted, isTrue);

          when(() => repository.send(any()))
              .thenAnswer((_) async => 'not_enough_ap');
          await cubit.run(const BattleMoveOrdered(to));
          expect(cubit.state.notice!.refusal, 'not_enough_ap');
          expect(cubit.state.notice!.accepted, isFalse);
        },
      );

      test('M7.1 says when an order could not go out', () async {
        await play();
        when(() => repository.send(any())).thenThrow(StateError('stopped'));
        await cubit.run(const BattleUnitSelected('c-1'));

        await cubit.run(const BattleMoveOrdered(Position(0, 0, 0)));

        expect(cubit.state.notice!.refusal, equals(notSent));
      });

      test('M7.1 sends no order while it is not playing', () async {
        await cubit.run(const BattleSubscriptionRequested());
        connection.add(ConnectionStatus.connecting);
        snapshots.add(_snapshot);
        await cubit.run(const BattleUnitSelected('c-1'));

        await cubit.run(const BattleMoveOrdered(Position(0, 0, 0)));

        verifyNever(() => repository.send(any()));
        expect(cubit.state.notice, isNull);
      });

      test('M7.1 drops the answer of an order once closed', () async {
        await play();
        final answer = Completer<String?>();
        when(() => repository.send(any())).thenAnswer((_) => answer.future);
        await cubit.run(const BattleUnitSelected('c-1'));

        final move = cubit.run(const BattleMoveOrdered(Position(0, 0, 0)));
        await cubit.close();
        answer.complete(null);
        await move;

        expect(cubit.state.notice, isNull);
        verifyNever(repository.close);
      });
    });

    group('$BattleBloc at the end of the battle', () {
      test('M7.18 knows once the host has ended the battle, whose log the '
          'player may then read', () async {
        final recorded = FakeHost.recorded('clear_s-1');
        final cubit = realBattleBloc(
          FakeHost(
            view: recorded.view,
            updates: [
              TickUpdate(
                at: recorded.view.at + const Duration(minutes: 1),
                events: const [
                  BattleEnded(
                    winner: 'red',
                    kind: WinKind.relics,
                    eliminated: [],
                  ),
                ],
              ),
            ],
            accountId: recorded.accountId,
            sectionId: recorded.sectionId,
            team: recorded.team,
          ),
        );
        addTearDown(cubit.close);
        expect(cubit.state.ended, isFalse);
        // The log can be opened while the battle runs.
        expect(cubit.state.battleId, 'b-1');

        await cubit.run(const BattleSubscriptionRequested());
        await pumpEventQueue(times: 500);

        expect(cubit.state.ended, isTrue);
      });
    });

    group('$BattleBloc over a recorded stream', () {
      // What each section got from the start, and what a player who joins
      // the running battle later gets (`_late`).
      for (final name in [
        for (final weather in ['clear', 'fog'])
          for (final section in ['s-1', 's-2'])
            for (final from in ['', '_late']) '${weather}_$section$from',
      ]) {
        test('decision 3 and decision 237 $name ends with the section view the '
            'host holds, no more', () async {
          final host = FakeHost.recorded(name);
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
              MockAppwriteApiClient()..stubJwt(),
              transport: host,
              address: (_) async => Uri.parse('ws://host/v1/socket'),
            ),
          );
          final cubit = BattleBloc(
            repository: repository,
            preCheck: testPreCheck(),
          );
          addTearDown(cubit.close);

          await cubit.run(const BattleSubscriptionRequested());
          await pumpEventQueue(times: 500);

          // What the host holds for that section at the end of its stream.
          final end = FakeHost.recorded('${name.replaceAll('_late', '')}_host');
          expect(cubit.state.status, BattleStatus.playing);
          expect(
            cubit.state.units.keys,
            unorderedEquals([for (final unit in end.view.units) unit.unitId]),
          );
          expect(cubit.state.sectionId, host.sectionId);
          expect(cubit.state.team, host.team);
        });
      }
    });
  });
}

extension on MockAppwriteApiClient {
  void stubJwt() {
    when(createJwt).thenAnswer((_) async => 'jwt');
  }
}
