part of 'shop_bloc.dart';

/// What the shop is asked.
sealed class ShopEvent extends Equatable {
  const new();

  @override
  List<Object?> get props => [];
}

/// Follow the section's view, and the battle time every second. Add it
/// before the battle connects, so that no snapshot is missed.
final class ShopSubscriptionRequested extends ShopEvent {
  /// Follow the view.
  const new();
}

/// A second went by: the lock and the purchases are checked again.
final class ShopTicked extends ShopEvent {
  /// A second went by.
  const new();
}

/// Buy a unit of [unitType] from the roster.
final class ShopUnitPurchaseRequested extends ShopEvent {
  /// Buy a [unitType].
  const new(this.unitType);

  /// The unit type.
  final String unitType;

  @override
  List<Object?> get props => [unitType];
}

/// Buy [weapon] from the roster, for the section's storage.
final class ShopWeaponPurchaseRequested extends ShopEvent {
  /// Buy [weapon].
  const new(this.weapon);

  /// The weapon.
  final String weapon;

  @override
  List<Object?> get props => [weapon];
}
