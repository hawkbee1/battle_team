import 'dart:async';

import 'package:battle_team/battle/data/battle_repository.dart';
import 'package:bloc/bloc.dart';

/// {@template battle_clock_cubit}
/// The battle time the client shows, once a second: what the countdowns and
/// the timers on the screen count by between the host's messages (stack
/// decision 8). Null before the host's first message.
///
/// It ticks every second, and at once when the connection changes, so that
/// the time is there as soon as the host answers the sign-in. A label builds
/// on it; a cubit that stamps or checks an order reads the exact time from
/// the repository instead.
/// {@endtemplate}
class BattleClockCubit extends Cubit<Duration?> {
  /// {@macro battle_clock_cubit}
  new({required BattleRepository repository})
    : _repository = repository,
      super(repository.battleTime);

  final BattleRepository _repository;
  StreamSubscription<Object?>? _connection;
  Timer? _timer;

  /// Starts to tick.
  void start() {
    _connection = _repository.connection.listen((_) => _tick());
    _timer = Timer.periodic(const Duration(seconds: 1), (_) => _tick());
  }

  void _tick() => emit(_repository.battleTime);

  @override
  Future<void> close() async {
    _timer?.cancel();
    await _connection?.cancel();
    await super.close();
  }
}
