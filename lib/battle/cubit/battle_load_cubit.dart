import 'package:battle_team/battle/data/battle_loader.dart';
import 'package:bloc/bloc.dart';
import 'package:equatable/equatable.dart';

part 'battle_load_state.dart';

/// {@template battle_load_cubit}
/// Loads what a battle plays on, with the share of the loads done while it
/// loads; [load] again after a failure.
/// {@endtemplate}
class BattleLoadCubit extends Cubit<BattleLoadState> {
  /// {@macro battle_load_cubit}
  new({required this._loader, required this._mapId, required this._battleId})
    : super(const BattleLoading(0));

  final BattleLoader _loader;
  final String _mapId;
  final String _battleId;

  /// Loads the battle.
  Future<void> load() async {
    var done = 0;
    emit(const BattleLoading(0));
    try {
      final data = await _loader.load(
        mapId: _mapId,
        battleId: _battleId,
        onStep: () {
          done++;
          if (!isClosed) emit(BattleLoading(done / BattleLoader.steps));
        },
      );
      if (isClosed) return;
      emit(BattleLoaded(data));
    } on Object catch (error, stackTrace) {
      if (isClosed) return;
      addError(error, stackTrace);
      emit(const BattleLoadFailed());
    }
  }
}
