import 'dart:async';

import 'package:battle_team/battle/battle.dart';
import 'package:battle_team/clock/cubit/battle_clock_cubit.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../../helpers/mocks.dart';

// The tests run as widget tests for their fake time: `tester.pump` moves the
// clock's timer on.
void main() {
  group(BattleClockCubit, () {
    late MockBattleRepository repository;
    late StreamController<ConnectionStatus> connection;

    setUp(() {
      repository = MockBattleRepository();
      connection = StreamController<ConnectionStatus>.broadcast(sync: true);
      addTearDown(connection.close);
      when(() => repository.connection).thenAnswer((_) => connection.stream);
      when(() => repository.battleTime).thenReturn(null);
    });

    testWidgets("stack decision 8 shows no time before the host's first "
        'message', (tester) async {
      final clock = BattleClockCubit(repository: repository)..start();
      addTearDown(clock.close);

      expect(clock.state, isNull);
    });

    testWidgets('stack decision 8 starts at the battle time the client shows', (
      tester,
    ) async {
      when(() => repository.battleTime).thenReturn(const Duration(hours: 1));

      final clock = BattleClockCubit(repository: repository);
      addTearDown(clock.close);

      expect(clock.state, const Duration(hours: 1));
    });

    testWidgets('stack decision 8 shows the battle time once a second', (
      tester,
    ) async {
      final clock = BattleClockCubit(repository: repository)..start();
      addTearDown(clock.close);
      when(() => repository.battleTime).thenReturn(const Duration(hours: 1));

      await tester.pump(const Duration(milliseconds: 999));
      expect(clock.state, isNull);

      await tester.pump(const Duration(milliseconds: 1));
      expect(clock.state, const Duration(hours: 1));

      when(() => repository.battleTime)
          .thenReturn(const Duration(hours: 1, seconds: 1));
      await tester.pump(const Duration(seconds: 1));
      expect(clock.state, const Duration(hours: 1, seconds: 1));
    });

    testWidgets('stack decision 8 shows the battle time at once when the '
        'connection changes: the host answered the sign-in', (tester) async {
      final clock = BattleClockCubit(repository: repository)..start();
      addTearDown(clock.close);
      when(() => repository.battleTime).thenReturn(const Duration(hours: 2));

      connection.add(ConnectionStatus.connected);

      expect(clock.state, const Duration(hours: 2));
    });

    // In real time: a closed cubit that ticked would throw, failing the test.
    test('stops ticking once closed', () async {
      final clock = BattleClockCubit(repository: repository)..start();
      await clock.close();
      clearInteractions(repository);

      connection.add(ConnectionStatus.lost);
      await Future<void>.delayed(const Duration(milliseconds: 1100));

      verifyNever(() => repository.battleTime);
    });
  });
}
