import 'package:battle_team/battle/data/battle_repository.dart';
import 'package:battle_team/fog/model/fog_model.dart';
import 'package:battle_team/fog/model/fog_tracker.dart';
import 'package:bloc/bloc.dart';
import 'package:equatable/equatable.dart';
import 'package:logging/logging.dart';

part 'fog_event.dart';
part 'fog_state.dart';

/// {@template fog_bloc}
/// The fog of the battle screen (M7 Issue 9, MAP-27, MAP-29, MAP-33): it
/// follows the section's view and keeps the ground the section sees, in sight
/// now, seen once, or never seen, through its tracker.
///
/// A bloc of its own, on the same repository as the `BattleBloc`: the two
/// read the same snapshots and share nothing else. It reads the section's own
/// units, its team's HQ (HQ-52, decision 264), the weather and the
/// delta layer, which every section knows (MAP-49), and computes no rule
/// (decision 3): the host decides what a unit sees, this only shows it.
///
/// It logs on `battle_team.FogBloc` when it starts. The grid is view state:
/// never a unit, a position or a cell (decision 237).
/// {@endtemplate}
class FogBloc extends Bloc<FogEvent, FogState> {
  /// {@macro fog_bloc}
  new({required this._repository, required FogTracker tracker})
    : _tracker = tracker,
      super(FogState(model: tracker.model)) {
    on<FogSubscriptionRequested>(_onSubscriptionRequested);
  }

  /// Where the battle's data comes from, the battle cubit's own.
  final BattleRepository _repository;

  /// What the section's sight lights.
  final FogTracker _tracker;

  static final _log = Logger('battle_team.FogBloc');

  Future<void> _onSubscriptionRequested(
    FogSubscriptionRequested event,
    Emitter<FogState> emit,
  ) {
    _log.info('following the section view');
    return emit.onEach(
      _repository.snapshots,
      onData: (snapshot) {
        final model = _tracker.update(
          units: snapshot.units.values,
          weather: snapshot.weather,
          world: snapshot.world,
          worldVersion: snapshot.worldVersion,
        );
        // Nothing while the ground in sight stays the same.
        if (model != null) {
          emit(FogState(model: model, revision: state.revision + 1));
        }
      },
    );
  }
}
