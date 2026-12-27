import 'dart:async';

import 'package:battle_team/battle/data/battle_repository.dart';
import 'package:bloc/bloc.dart';
import 'package:equatable/equatable.dart';

part 'battle_clock_event.dart';

/// {@template battle_clock_bloc}
/// The battle time the client shows, once a second: what the countdowns and
/// the timers on the screen count by between the host's messages (stack
/// decision 8). Null before the host's first message.
///
/// Once started it ticks every second, and at once when the connection
/// changes, so that the time is there as soon as the host answers the
/// sign-in. A label builds on it; a bloc that stamps or checks an order reads
/// the exact time from the repository instead.
/// {@endtemplate}
class BattleClockBloc extends Bloc<BattleClockEvent, Duration?> {
  /// {@macro battle_clock_bloc}
  new({required BattleRepository repository})
    : _repository = repository,
      super(repository.battleTime) {
    on<BattleClockStarted>(_onStarted);
    on<BattleClockTicked>(_onTicked);
  }

  final BattleRepository _repository;
  Timer? _ticker;

  Future<void> _onStarted(BattleClockStarted event, Emitter<Duration?> emit) {
    _ticker ??= Timer.periodic(
      const Duration(seconds: 1),
      (_) => add(const BattleClockTicked()),
    );
    return emit.forEach(
      _repository.connection,
      onData: (_) => _repository.battleTime,
    );
  }

  void _onTicked(BattleClockTicked event, Emitter<Duration?> emit) =>
      emit(_repository.battleTime);

  @override
  Future<void> close() {
    _ticker?.cancel();
    return super.close();
  }
}
