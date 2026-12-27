part of 'share_bloc.dart';

/// What the share menu is asked.
sealed class ShareEvent extends Equatable {
  const new();

  @override
  List<Object?> get props => [];
}

/// Follow the section's view. Add it before the battle connects, so that no
/// snapshot is missed.
final class ShareSubscriptionRequested extends ShareEvent {
  /// Follow the view.
  const new();
}

/// The menu opens toward the teammate commander [receiverId], with no amount
/// typed.
final class ShareOpened extends ShareEvent {
  /// Opens toward [receiverId].
  const new(this.receiverId);

  /// The commander the menu sends to.
  final String receiverId;

  @override
  List<Object?> get props => [receiverId];
}

/// The player typed [value] as the amount of money to send.
final class ShareAmountChanged extends ShareEvent {
  /// [value] typed.
  const new(this.value);

  /// What was typed.
  final String value;

  @override
  List<Object?> get props => [value];
}

/// Send the section's unit [unitId] to the receiver.
final class ShareUnitSendRequested extends ShareEvent {
  /// Send [unitId].
  const new(this.unitId);

  /// The unit.
  final String unitId;

  @override
  List<Object?> get props => [unitId];
}

/// Send the amount typed to the receiver's section.
final class ShareMoneySendRequested extends ShareEvent {
  /// Send the money.
  const new();
}
