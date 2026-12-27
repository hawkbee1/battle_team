part of 'alerts_bloc.dart';

/// What the alerts are asked.
sealed class AlertsEvent extends Equatable {
  const new();

  @override
  List<Object?> get props => [];
}

/// Listen to the alerts and the section's view. Add it before the battle
/// connects, so that the alerts the host sends on connecting are not missed.
final class AlertsSubscriptionRequested extends AlertsEvent {
  /// Listen.
  const new();
}

/// The player dismissed the banner [id].
final class AlertsBannerDismissed extends AlertsEvent {
  /// The banner [id] is dismissed.
  const new(this.id);

  /// The banner.
  final int id;

  @override
  List<Object?> get props => [id];
}
