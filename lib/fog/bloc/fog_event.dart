part of 'fog_bloc.dart';

/// What the fog is asked.
sealed class FogEvent extends Equatable {
  const new();

  @override
  List<Object?> get props => [];
}

/// Follow the section's view. Add it before the battle connects, so that no
/// snapshot is missed.
final class FogSubscriptionRequested extends FogEvent {
  /// Follow the section's view.
  const new();
}
