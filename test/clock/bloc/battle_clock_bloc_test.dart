import 'dart:async';

import 'package:battle_team/battle/battle.dart';
import 'package:battle_team/clock/bloc/battle_clock_bloc.dart';
import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../../helpers/mocks.dart';

void main() {
  group(BattleClockBloc, () {
    late MockBattleRepository repository;
    late StreamController<ConnectionStatus> connection;

    setUp(() {
      repository = MockBattleRepository();
      connection = StreamController<ConnectionStatus>.broadcast(sync: true);
      addTearDown(connection.close);
      when(() => repository.connection).thenAnswer((_) => connection.stream);
      when(() => repository.battleTime).thenReturn(null);
    });

    BattleClockBloc build() => BattleClockBloc(repository: repository);

    group('constructor', () {
      test(
        "stack decision 8 shows no time before the host's first message",
        () {
          expect(build().state, isNull);
        },
      );

      test('stack decision 8 starts at the battle time the client shows', () {
        when(() => repository.battleTime).thenReturn(const Duration(hours: 1));

        expect(build().state, equals(const Duration(hours: 1)));
      });
    });

    group(BattleClockTicked, () {
      blocTest<BattleClockBloc, Duration?>(
        'stack decision 8 shows the battle time at each tick',
        build: build,
        act: (clock) {
          when(() => repository.battleTime)
              .thenReturn(const Duration(hours: 1));
          clock.add(const BattleClockTicked());
        },
        expect: () => const [Duration(hours: 1)],
      );
    });

    group(BattleClockStarted, () {
      blocTest<BattleClockBloc, Duration?>(
        'stack decision 8 shows the battle time at once when the connection '
        'changes: the host answered the sign-in',
        build: build,
        act: (clock) async {
          clock.add(const BattleClockStarted());
          await pumpEventQueue();
          when(() => repository.battleTime)
              .thenReturn(const Duration(hours: 2));
          connection.add(ConnectionStatus.connected);
        },
        expect: () => const [Duration(hours: 2)],
      );

      // Fake time: `tester.pump` moves the clock's timer on.
      testWidgets('stack decision 8 ticks once a second', (tester) async {
        final clock = build()..add(const BattleClockStarted());
        when(() => repository.battleTime).thenReturn(const Duration(hours: 1));

        await tester.pump(const Duration(milliseconds: 999));
        expect(clock.state, isNull);

        await tester.pump(const Duration(milliseconds: 1));
        expect(clock.state, equals(const Duration(hours: 1)));

        when(() => repository.battleTime)
            .thenReturn(const Duration(hours: 1, seconds: 1));
        await tester.pump(const Duration(seconds: 1));
        expect(clock.state, equals(const Duration(hours: 1, seconds: 1)));

        // Its ticks stop at once; made in fake time, it is not awaited.
        unawaited(clock.close());
      });

      test('stops following the connection once closed', () async {
        final clock = build()..add(const BattleClockStarted());
        await pumpEventQueue();
        expect(connection.hasListener, isTrue);

        await clock.close();

        expect(connection.hasListener, isFalse);
      });
    });
  });
}
