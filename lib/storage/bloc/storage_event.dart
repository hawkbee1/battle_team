part of 'storage_bloc.dart';

/// What the storage is asked.
sealed class StorageEvent extends Equatable {
  const new();

  @override
  List<Object?> get props => [];
}

/// Follow the section's view, and the battle time every second. Add it
/// before the battle connects, so that no snapshot is missed.
final class StorageSubscriptionRequested extends StorageEvent {
  /// Follow the view.
  const new();
}

/// A second went by: the lock, the recalls and the AP are read again.
final class StorageTicked extends StorageEvent {
  /// A second went by.
  const new();
}

/// Store [unitId] at once next to the portal, or recall it from afar.
final class StorageStoreRequested extends StorageEvent {
  /// Store or recall [unitId].
  const new(this.unitId);

  /// The unit.
  final String unitId;

  @override
  List<Object?> get props => [unitId];
}

/// Bring the stored unit [unitId] out next to the portal.
final class StorageDeployRequested extends StorageEvent {
  /// Deploy [unitId].
  const new(this.unitId);

  /// The unit.
  final String unitId;

  @override
  List<Object?> get props => [unitId];
}
