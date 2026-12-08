import 'package:battle_team/battle/battle.dart';
import 'package:battle_team/clock/cubit/battle_clock_cubit.dart';
import 'package:bloc_test/bloc_test.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'mocks.dart';

/// A clock that shows the battle time [time] and never ticks.
BattleClockCubit clockAt(Duration? time) {
  final clock = MockBattleClockCubit();
  whenListen(clock, const Stream<Duration?>.empty(), initialState: time);
  return clock;
}

/// The real clock over [repository], for a `MultiBlocProvider`: made in the
/// tree, it ticks by the test's time (`tester.pump`) and stops with the
/// tree. A mocked repository needs its `connection` stubbed.
BlocProvider<BattleClockCubit> clockOver(BattleRepository repository) =>
    BlocProvider(
      create: (_) => BattleClockCubit(repository: repository)..start(),
    );

/// [child] under the real clock over [repository] (`clockOver`).
Widget withClock(BattleRepository repository, {required Widget child}) =>
    BlocProvider(
      create: (_) => BattleClockCubit(repository: repository)..start(),
      child: child,
    );
