part of 'shop_bloc.dart';

/// {@template purchase_notice}
/// The answer to the last purchase: the host's, or the pre-check's when it
/// expected a refusal and the order was not sent.
/// {@endtemplate}
class PurchaseNotice extends Equatable {
  /// {@macro purchase_notice}
  const new({required this.order, required this.item, this.refusal});

  /// The order, as a word: `buy_unit` or `buy_weapon`.
  final String order;

  /// What was bought: a unit type or a weapon type.
  final String item;

  /// Why it was refused; null when the host accepted it.
  final String? refusal;

  @override
  List<Object?> get props => [order, item, refusal];
}

/// {@template shop_state}
/// What the shop shows: the host's roster, the section's money and lock, its
/// own units (for the room it has and the weapons a unit may use), what the
/// client expects of each purchase, and the answer to the last purchase.
/// Everything is the section's own view (HQ-29, decision 237).
/// {@endtemplate}
class ShopState extends Equatable {
  /// {@macro shop_state}
  const new({
    this.roster,
    this.section,
    this.units = const {},
    this.team,
    this.sectionId,
    this.portal,
    this.notice,
    this.revision = 0,
    this.lockRemaining,
    this.unitChecks = const {},
    this.weaponChecks = const {},
  });

  /// What the battle lets the section buy; null until the host sent it.
  final Roster? roster;

  /// The section's own state: its money and its lock.
  final SectionPrivate? section;

  /// The units the section sees, by ID.
  final Map<String, UnitView> units;

  /// The player's team.
  final String? team;

  /// The player's section.
  final String? sectionId;

  /// Where bought units arrive: the position of its team's HQ, once the
  /// section sees it.
  final Position? portal;

  /// The answer to the last purchase.
  final PurchaseNotice? notice;

  /// Grows with each message of the host.
  final int revision;

  /// How long the section's lock has to run at the battle time now; null
  /// when it is not locked (HQ-35).
  final Duration? lockRemaining;

  /// What the client expects of buying each unit type of the roster, by
  /// type (ECO-04, HQ-46): display only, the host decides.
  final Map<String, PreChecked> unitChecks;

  /// What the client expects of buying each weapon of the roster, by weapon
  /// (COMBAT-27): display only, the host decides.
  final Map<String, PreChecked> weaponChecks;

  /// The section's own units, wherever they are, in ID order.
  List<UnitView> get ownUnits => [
    for (final unit in units.values)
      if (unit.sectionId == sectionId && unit.private != null) unit,
  ]..sort((a, b) => a.unitId.compareTo(b.unitId));

  /// The roster's weapons a unit of [unitType] may use, in the roster's
  /// order (COMBAT-26); none before the roster, or for a type it does not
  /// sell.
  List<RosterWeapon> weaponsFor(String unitType) {
    final roster = this.roster;
    if (roster == null) return const [];
    final usable = {
      for (final unit in roster.units)
        if (unit.unitType == unitType) ...unit.weapons,
    };
    return [
      for (final weapon in roster.weapons)
        if (usable.contains(weapon.weapon)) weapon,
    ];
  }

  /// This state with the values given; [portal], [notice] and
  /// [lockRemaining] are functions so that they can be cleared.
  ShopState copyWith({
    Roster? roster,
    SectionPrivate? section,
    Map<String, UnitView>? units,
    String? team,
    String? sectionId,
    Position? Function()? portal,
    PurchaseNotice? Function()? notice,
    int? revision,
    Duration? Function()? lockRemaining,
    Map<String, PreChecked>? unitChecks,
    Map<String, PreChecked>? weaponChecks,
  }) => ShopState(
    roster: roster ?? this.roster,
    section: section ?? this.section,
    units: units ?? this.units,
    team: team ?? this.team,
    sectionId: sectionId ?? this.sectionId,
    portal: portal == null ? this.portal : portal(),
    notice: notice == null ? this.notice : notice(),
    revision: revision ?? this.revision,
    lockRemaining: lockRemaining == null ? this.lockRemaining : lockRemaining(),
    unitChecks: unitChecks ?? this.unitChecks,
    weaponChecks: weaponChecks ?? this.weaponChecks,
  );

  @override
  List<Object?> get props => [
    roster,
    section,
    units,
    team,
    sectionId,
    portal,
    notice,
    revision,
    lockRemaining,
    unitChecks,
    weaponChecks,
  ];
}
