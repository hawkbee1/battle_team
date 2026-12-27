import 'dart:async';

import 'package:battle_protocol/battle_protocol.dart';
import 'package:battle_team/alerts/bloc/alerts_bloc.dart';
import 'package:battle_team/battle/battle.dart';
import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fog.dart';
import '../../helpers/log_capture.dart';

BattleSnapshot _snapshot({
  List<RelicView> relics = const [],
  HoldView? hold,
  bool whole = true,
}) => BattleSnapshot(
  units: const {},
  relics: relics,
  hold: hold,
  section: whole ? const SectionPrivate(money: 0, xp: 0) : null,
);

const _alert = RelicAlert(
  at: Duration(hours: 2),
  relicId: 'relic-1',
  team: 'red',
);

const _relics = [
  RelicView(relicId: 'relic-1', position: Position(0, 0, 0), owner: 'red'),
  RelicView(relicId: 'relic-2', position: Position(0, 0, 0), owner: 'blue'),
  RelicView(relicId: 'relic-3', position: Position(0, 0, 0), owner: 'red'),
  RelicView(relicId: 'relic-4', position: Position(0, 0, 0)),
];

const _redHold = HoldView(
  team: 'red',
  since: Duration(minutes: 30),
  winsAt: Duration(hours: 25),
);

void main() {
  group(AlertsBloc, () {
    late StreamController<BattleSnapshot> snapshots;
    late StreamController<RelicAlert> alerts;
    late LogCapture logs;

    setUp(() {
      logs = LogCapture();
      snapshots = StreamController<BattleSnapshot>.broadcast(sync: true);
      alerts = StreamController<RelicAlert>.broadcast(sync: true);
      addTearDown(() async {
        await logs.cancel();
        await snapshots.close();
        await alerts.close();
      });
    });

    /// Listening, over the test's streams.
    AlertsBloc build() => alertsBloc(snapshots.stream, alerts: alerts.stream);

    /// Lets the bloc start to listen, then [then].
    Future<void> listening(void Function() then) async {
      await pumpEventQueue();
      then();
    }

    test('M7.9 starts with nothing to show', () {
      final bloc = build();
      addTearDown(bloc.close);

      expect(bloc.state, equals(const AlertsState()));
    });

    group(AlertsSubscriptionRequested, () {
      blocTest<AlertsBloc, AlertsState>(
        'RELIC-10 the relic alert shows as a banner that names the relic and '
        'its new owner',
        build: build,
        act: (_) => listening(() => alerts.add(_alert)),
        verify: (bloc) => expect(
          bloc.state.banners,
          equals(const [
            RelicTaken(
              0,
              relicId: 'relic-1',
              team: 'red',
              at: Duration(hours: 2),
            ),
          ]),
        ),
      );

      blocTest<AlertsBloc, AlertsState>(
        'RELIC-10 decision 233 the relic alert shows once, also when it is '
        'received on connect and again after a crash',
        build: build,
        act: (_) => listening(
          () => alerts
            ..add(_alert)
            ..add(_alert)
            ..add(
              const RelicAlert(
                at: Duration(hours: 3),
                relicId: 'relic-1',
                team: 'blue',
              ),
            ),
        ),
        verify: (bloc) {
          expect(bloc.state.banners.map((banner) => banner.id), equals([0, 1]));
          expect(
            logs.lines,
            contains('FINE a relic alert came again; shown once'),
          );
        },
      );

      blocTest<AlertsBloc, AlertsState>(
        'MAP-49 the relics and their owners come from the view, whatever the '
        'fog',
        build: build,
        act: (_) => listening(() => snapshots.add(_snapshot(relics: _relics))),
        verify: (bloc) {
          expect(
            bloc.state.relics,
            equals([
              (relicId: 'relic-1', owner: 'red'),
              (relicId: 'relic-2', owner: 'blue'),
              (relicId: 'relic-3', owner: 'red'),
              (relicId: 'relic-4', owner: null),
            ]),
          );
          expect(bloc.state.owned('red'), equals(2));
          expect(bloc.state.owned('blue'), equals(1));
          expect(bloc.state.owned(null), equals(1));
          expect(bloc.state.owners, equals(['red', 'blue']));
        },
      );

      blocTest<AlertsBloc, AlertsState>(
        'MAP-49 nothing is shown before the whole view',
        build: build,
        act: (_) => listening(
          () => snapshots.add(_snapshot(relics: _relics, whole: false)),
        ),
        expect: () => const <AlertsState>[],
      );

      blocTest<AlertsBloc, AlertsState>(
        'M7.9 says nothing again while the relics and the countdown stay',
        build: build,
        act: (_) => listening(
          () => snapshots
            ..add(_snapshot(relics: _relics))
            ..add(_snapshot(relics: _relics))
            ..add(
              _snapshot(
                relics: [
                  ..._relics.take(3),
                  const RelicView(
                    relicId: 'relic-4',
                    position: Position(0, 0, 0),
                    owner: 'blue',
                  ),
                ],
              ),
            ),
        ),
        expect: () => [isA<AlertsState>(), isA<AlertsState>()],
        verify: (bloc) => expect(bloc.state.owned('blue'), equals(2)),
      );

      blocTest<AlertsBloc, AlertsState>(
        'RELIC-16 the countdown shows for every section, as a banner when it '
        'starts and in the strip while it runs',
        build: build,
        act: (_) => listening(
          () => snapshots.add(_snapshot(relics: _relics, hold: _redHold)),
        ),
        verify: (bloc) {
          expect(bloc.state.hold, equals(_redHold));
          expect(
            bloc.state.banners,
            equals(const [
              CountdownStarted(0, team: 'red', remaining: Duration(hours: 24)),
            ]),
          );
          expect(logs.lines, contains('INFO countdown running'));
        },
      );

      blocTest<AlertsBloc, AlertsState>(
        'RELIC-16 a countdown reset, and a countdown another team takes over, '
        'are alerts too',
        build: build,
        act: (_) => listening(
          () => snapshots
            ..add(
              _snapshot(
                hold: const HoldView(
                  team: 'red',
                  since: Duration.zero,
                  winsAt: Duration(hours: 25),
                ),
              ),
            )
            ..add(
              _snapshot(
                hold: const HoldView(
                  team: 'blue',
                  since: Duration(hours: 2),
                  winsAt: Duration(hours: 26),
                ),
              ),
            )
            ..add(_snapshot()),
        ),
        verify: (bloc) {
          expect(bloc.state.hold, isNull);
          expect(
            bloc.state.banners.map((banner) => banner.runtimeType),
            equals([CountdownStarted, CountdownStarted, CountdownReset]),
          );
          expect(logs.lines, contains('INFO countdown reset'));
        },
      );

      blocTest<AlertsBloc, AlertsState>(
        'a countdown already past is announced with no time left',
        build: build,
        act: (_) => listening(
          () => snapshots.add(
            _snapshot(
              hold: const HoldView(
                team: 'red',
                since: Duration.zero,
                winsAt: Duration(minutes: 30),
              ),
            ),
          ),
        ),
        verify: (bloc) => expect(
          (bloc.state.banners.single as CountdownStarted).remaining,
          equals(Duration.zero),
        ),
      );

      blocTest<AlertsBloc, AlertsState>(
        'decision 237 logs that an alert came, never which relic or team',
        build: build,
        act: (_) => listening(() => alerts.add(_alert)),
        verify: (_) {
          final text = logs.texts.join('\n');
          expect(text, contains('relic alert'));
          expect(text, isNot(contains('relic-1')));
          expect(text, isNot(contains('red')));
        },
      );
    });

    group(AlertsBannerDismissed, () {
      blocTest<AlertsBloc, AlertsState>(
        'M7.9 a banner stays until the player dismisses it',
        build: build,
        act: (bloc) async {
          await listening(
            () => alerts
              ..add(_alert)
              ..add(
                const RelicAlert(
                  at: Duration(hours: 3),
                  relicId: 'relic-2',
                  team: 'red',
                ),
              ),
          );
          snapshots.add(_snapshot(relics: _relics));
          bloc.add(const AlertsBannerDismissed(0));
          await pumpEventQueue();
          expect(bloc.state.banners.map((banner) => banner.id), equals([1]));
          bloc.add(const AlertsBannerDismissed(1));
        },
        verify: (bloc) => expect(bloc.state.banners, isEmpty),
      );
    });
  });

  group(AlertsState, () {
    test('M7.9 banners and states compare by what they hold', () {
      expect(const CountdownReset(3), equals(const CountdownReset(3)));
      expect(const CountdownReset(3), isNot(equals(const CountdownReset(4))));
      expect(const AlertsState(), equals(const AlertsState()));
      expect(
        const AlertsState(),
        isNot(equals(const AlertsState(revision: 1))),
      );
    });

    test('M7.9 a state changed in one part keeps the others', () {
      const state = AlertsState(
        relics: [(relicId: 'relic-1', owner: 'red')],
        banners: [CountdownReset(7)],
      );

      final next = state.copyWith(hold: () => null);

      expect(next.relics, equals(state.relics));
      expect(next.banners, equals(state.banners));
      expect(next.revision, equals(state.revision + 1));
    });
  });
}
