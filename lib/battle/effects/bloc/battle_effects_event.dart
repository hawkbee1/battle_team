part of 'battle_effects_bloc.dart';

/// What the effects are asked.
sealed class BattleEffectsEvent extends Equatable {
  const new();

  @override
  List<Object?> get props => [];
}

/// Follow the host's updates. Add it before the battle connects, so that no
/// update is missed.
final class BattleEffectsSubscriptionRequested extends BattleEffectsEvent {
  /// Follow the updates.
  const new();
}
