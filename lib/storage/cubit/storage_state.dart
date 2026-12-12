part of 'storage_cubit.dart';

/// {@template storage_state}
/// What the storage view shows: the section's own units, its lock and its
/// prisoners, the recalls it runs, the units it sees (for the enemy that
/// blocks a deployment), what storing or deploying each unit would do at the
/// battle time now, and the answer to the last order. Everything comes
/// from the section's own view (HQ-29, decision 237): nothing of another
/// section's storage.
/// {@endtemplate}
class StorageState extends Equatable {
  /// {@macro storage_state}
  const new({
    this.units = const {},
    this.sectionId,
    this.portal,
    this.section,
    this.lockedUntil,
    this.capacity,
    this.prisoners = const [],
    this.recalls = const {},
    this.notice,
    this.revision = 0,
    this.blockRadiusM = 0,
    this.lockRemaining,
    this.recallsLeft = const {},
    this.storePlans = const {},
    this.deployChecks = const {},
    this.deployCosts = const {},
    this.ap = const {},
  });

  /// The units the section sees, by ID.
  final Map<String, UnitView> units;

  /// The player's section.
  final String? sectionId;

  /// Where the section stores and deploys: the position of its team's HQ,
  /// once the section sees it.
  final Position? portal;

  /// The section's own state (its XP sets its size cap, UNIT-39), once the
  /// host's whole view came.
  final SectionPrivate? section;

  /// The end of the section's full storage lock (HQ-35); null without one.
  final Duration? lockedUntil;

  /// How full the section is: its units on the field and in storage against
  /// the maxima of its commander's level (UNIT-39, UNIT-40); null until the
  /// host's whole view came.
  final SectionCapacity? capacity;

  /// The units of other sections the section holds prisoner (HQ-37).
  final List<JoinedUnit> prisoners;

  /// The recalls the section's units run: the battle time each is stored.
  final Map<String, Duration> recalls;

  /// The host's answer to the last store, recall or deploy order.
  final OrderNotice? notice;

  /// Grows with each message of the host.
  final int revision;

  /// How close an enemy blocks a deployment, in metres
  /// (`storage.deploy_block_radius_m`, HQ-36).
  final double blockRadiusM;

  /// How long the lock has to run at the battle time now; null when the
  /// section is not locked (HQ-35).
  final Duration? lockRemaining;

  /// How long each recall has to run at the battle time now, by unit ID
  /// (HQ-32).
  final Map<String, Duration> recallsLeft;

  /// What a store order would do for each of the section's units, by unit
  /// ID: stored at once next to the portal, a recall from afar, or not
  /// possible and why (HQ-31, HQ-32). Display only, the host decides.
  final Map<String, StorePlan> storePlans;

  /// What the client expects of deploying each stored unit, by unit ID
  /// (HQ-33 to HQ-36). Display only, the host decides.
  final Map<String, PreChecked> deployChecks;

  /// The AP deploying each stored unit costs, by unit ID: `storage.deploy_ap`,
  /// none for the commander (HQ-33, decision 257).
  final Map<String, double> deployCosts;

  /// The AP of each of the section's units at the battle time now, by unit
  /// ID.
  final Map<String, double> ap;

  /// The section's units, in ID order.
  List<UnitView> get sectionUnits => [
    for (final unit in units.values)
      if (unit.sectionId == sectionId) unit,
  ]..sort((a, b) => a.unitId.compareTo(b.unitId));

  /// The section's units in storage, in ID order (HQ-29: only its own).
  List<UnitView> get stored => [
    for (final unit in sectionUnits)
      if (unit.private?.place == UnitPlace.stored) unit,
  ];

  /// This state with the values given; [lockedUntil], [portal], [section],
  /// [capacity], [notice] and [lockRemaining] are functions so that they can
  /// be cleared.
  StorageState copyWith({
    Map<String, UnitView>? units,
    String? sectionId,
    Position? Function()? portal,
    SectionPrivate? Function()? section,
    Duration? Function()? lockedUntil,
    SectionCapacity? Function()? capacity,
    List<JoinedUnit>? prisoners,
    Map<String, Duration>? recalls,
    OrderNotice? Function()? notice,
    int? revision,
    Duration? Function()? lockRemaining,
    Map<String, Duration>? recallsLeft,
    Map<String, StorePlan>? storePlans,
    Map<String, PreChecked>? deployChecks,
    Map<String, double>? deployCosts,
    Map<String, double>? ap,
  }) => StorageState(
    units: units ?? this.units,
    sectionId: sectionId ?? this.sectionId,
    portal: portal == null ? this.portal : portal(),
    section: section == null ? this.section : section(),
    lockedUntil: lockedUntil == null ? this.lockedUntil : lockedUntil(),
    capacity: capacity == null ? this.capacity : capacity(),
    prisoners: prisoners ?? this.prisoners,
    recalls: recalls ?? this.recalls,
    notice: notice == null ? this.notice : notice(),
    revision: revision ?? this.revision,
    blockRadiusM: blockRadiusM,
    lockRemaining: lockRemaining == null ? this.lockRemaining : lockRemaining(),
    recallsLeft: recallsLeft ?? this.recallsLeft,
    storePlans: storePlans ?? this.storePlans,
    deployChecks: deployChecks ?? this.deployChecks,
    deployCosts: deployCosts ?? this.deployCosts,
    ap: ap ?? this.ap,
  );

  @override
  List<Object?> get props => [
    units,
    sectionId,
    portal,
    section,
    lockedUntil,
    capacity,
    prisoners,
    recalls,
    notice,
    revision,
    blockRadiusM,
    lockRemaining,
    recallsLeft,
    storePlans,
    deployChecks,
    deployCosts,
    ap,
  ];
}
