import 'package:battle_team/battle/data/battle_repository.dart';
import 'package:battle_team/battle/shots/shot_effect.dart';
import 'package:battle_team/battle/shots/shot_effects.dart';
import 'package:battle_team/battle/sounds/sound_cue.dart';
import 'package:battle_team/battle/sounds/sound_cues.dart';
import 'package:bloc/bloc.dart';
import 'package:equatable/equatable.dart';

part 'battle_effects_event.dart';
part 'battle_effects_state.dart';

/// {@template battle_effects_bloc}
/// What the section sees and hears for a moment after each update of the
/// host: the shots to draw (`ShotEffects` cuts them down to what the section
/// was told, decisions 234 and 237) and the sounds to play (`SoundCues`: the
/// shots, the injuries and the deaths, the units that set off, the end of the
/// battle for the player's team). Each update that brings some is a new
/// state, with a [BattleEffectsState.sequence] of its own: the 3D world and
/// the audio listen to it, and draw or play each once.
/// {@endtemplate}
class BattleEffectsBloc extends Bloc<BattleEffectsEvent, BattleEffectsState> {
  /// {@macro battle_effects_bloc}
  new({required this._repository}) : super(const BattleEffectsState()) {
    on<BattleEffectsSubscriptionRequested>(_onSubscriptionRequested);
  }

  final BattleRepository _repository;

  final _shots = ShotEffects();

  Future<void> _onSubscriptionRequested(
    BattleEffectsSubscriptionRequested event,
    Emitter<BattleEffectsState> emit,
  ) => emit.onEach(
    _repository.updates,
    onData: (update) {
      final shots = _shots.of(update.message, update.view);
      final sounds = const SoundCues().of(
        update.message,
        update.view,
        shots,
        team: update.team,
      );
      if (shots.isEmpty && sounds.isEmpty) return;
      emit(
        BattleEffectsState(
          shots: shots,
          sounds: sounds,
          sequence: state.sequence + 1,
        ),
      );
    },
  );
}
