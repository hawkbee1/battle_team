import 'package:battle_team/battle/battle.dart';
import 'package:battle_team/clock/bloc/battle_clock_bloc.dart';
import 'package:bloc_test/bloc_test.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'mocks.dart';

/// A clock that shows the battle time [time] and never ticks.
BattleClockBloc clockAt(Duration? time) {
  final clock = MockBattleClockBloc();
  whenListen(clock, const Stream<Duration?>.empty(), initialState: time);
  return clock;
}

/// The real clock over [repository], for a `MultiBlocProvider`: made in the
/// tree, it ticks by the test's time (`tester.pump`) and stops with the
/// tree. A mocked repository needs its `connection` stubbed.
BlocProvider<BattleClockBloc> clockOver(BattleRepository repository) =>
    BlocProvider(
      create: (_) =>
          BattleClockBloc(repository: repository)
            ..add(const BattleClockStarted()),
    );

/// [child] under the real clock over [repository] (`clockOver`).
Widget withClock(BattleRepository repository, {required Widget child}) =>
    BlocProvider(
      create: (_) =>
          BattleClockBloc(repository: repository)
            ..add(const BattleClockStarted()),
      child: child,
    );
