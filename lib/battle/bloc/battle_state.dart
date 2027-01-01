part of 'battle_bloc.dart';

/// Where the battle screen stands.
enum BattleStatus {
  /// Finding the battle's host and signing in to it.
  connecting,

  /// Signed in: the view is kept up to date and orders go out.
  playing,

  /// Lost the host; coming back.
  lost,

  /// Stopped for good: the host or Appwrite refused, or the battle ended.
  stopped,
}

/// {@template view_mode}
/// How the battle is seen (decision 5): from above, or through the eyes of
/// one of the section's units. The view picks the camera of the mode (the
/// camera Strategy); the state holds no camera.
/// {@endtemplate}
sealed class ViewMode extends Equatable {
  /// {@macro view_mode}
  const new();
}

/// The battle seen from above.
final class TopDownMode extends ViewMode {
  /// Seen from above.
  const new();

  @override
  List<Object?> get props => [];
}

/// The battle seen through the eyes of the section's unit [unitId].
final class FirstPersonMode extends ViewMode {
  /// Through the eyes of [unitId].
  const new(this.unitId);

  /// The unit whose eyes these are.
  final String unitId;

  @override
  List<Object?> get props => [unitId];
}

/// {@template order_notice}
/// The answer to the player's last order: the host's, or the pre-check's when
/// it expected a refusal and the order was not sent.
/// {@endtemplate}
class OrderNotice extends Equatable {
  /// {@macro order_notice}
  const new({required this.order, required this.unitId, this.refusal});

  /// The order, as a word: `move`, `fire`, `reload`.
  final String order;

  /// The unit it was for.
  final String unitId;

  /// Why the host refused it; null when accepted.
  final String? refusal;

  /// Whether the host accepted it.
  bool get accepted => refusal == null;

  @override
  List<Object?> get props => [order, unitId, refusal];
}

/// {@template pending_move}
/// A move the player has previewed and not yet confirmed (M7 Issue 8): the
/// [unitId] it is for, where the unit stood ([from]) when it was planned, and
/// the [plan], which is a path and its cost, or the refusal the client
/// expects. Nothing has been sent.
/// {@endtemplate}
class PendingMove extends Equatable {
  /// {@macro pending_move}
  const new({required this.unitId, required this.from, required this.plan});

  /// The unit.
  final String unitId;

  /// Where it stood when the move was planned: a preview of a unit that has
  /// moved since is dropped.
  final Position from;

  /// What the client expects.
  final MovePlan plan;

  /// The points of the path to draw; none for a refusal.
  List<Position>? get points => switch (plan) {
    MovePreview(:final points) => points,
    _ => null,
  };

  @override
  List<Object?> get props => [unitId, from, plan];
}

/// {@template arrival_note}
/// The host's arrival for a confirmed move differs from the preview's (stack
/// decision 8): the host's answer counts, and this says by how much. [host]
/// and [expected] are battle times.
/// {@endtemplate}
class ArrivalNote extends Equatable {
  /// {@macro arrival_note}
  const new({required this.unitId, required this.expected, required this.host});

  /// The unit that moves.
  final String unitId;

  /// The arrival the preview showed.
  final Duration expected;

  /// The arrival the host gave.
  final Duration host;

  /// How much later the host has the unit arrive; negative when earlier.
  Duration get difference => host - expected;

  @override
  List<Object?> get props => [unitId, expected, host];
}

/// {@template battle_state}
/// What the battle screen shows: the section's view, the selected unit and the
/// last answer.
/// {@endtemplate}
class BattleState extends Equatable {
  /// {@macro battle_state}
  const new({
    this.status = BattleStatus.connecting,
    this.units = const {},
    this.relics = const [],
    this.team,
    this.sectionId,
    this.weather,
    this.destroyed = const [],
    this.selectedId,
    this.targetId,
    this.aiming,
    this.managesHq = false,
    this.pendingMove,
    this.pendingAction,
    this.arrivalNote,
    this.storedWeapons = const [],
    this.storagePlaceId,
    this.viewMode = const TopDownMode(),
    this.notice,
    this.stopReason,
    this.ended = false,
    this.revision = 0,
    this.viewAt,
    this.recalls = const {},
    this.ap = const {},
    this.storePlan,
    this.actionBar = const [],
    this.aimOverlay,
    this.swaps = const {},
    this.magazine,
    this.camouflage,
    this.sectionLevel,
    this.sharing,
    this.shareWith,
    this.pots = const {},
    this.hint,
    this.placeOptions = const [],
    this.placeAt,
    this.placeTerrain,
    this.battleId,
  });

  /// Where it stands.
  final BattleStatus status;

  /// The units the section sees, by ID: its team's HQ among them (decision
  /// 265).
  final Map<String, UnitView> units;

  /// The relics.
  final List<RelicView> relics;

  /// The player's team.
  final String? team;

  /// The player's section.
  final String? sectionId;

  /// The battle's weather, a key of `terrain.yaml` `weather` (MAP-31); null
  /// until the host's whole view came.
  final String? weather;

  /// The cells of the objects destroyed in the battle, as the delta layer
  /// says (MAP-09, MAP-28), which every section knows (MAP-49): the 3D
  /// world draws no building there. A new list only when the layer changed.
  final List<Cell> destroyed;

  /// The selected unit: one of the section's, or one its team owns (the
  /// HQ), which every player of the team selects and only its manager
  /// orders (HQ-09, decision 263).
  final String? selectedId;

  /// The unit the selected one would fire at: one the section sees, of
  /// another section (COMBAT-11).
  final String? targetId;

  /// The action the player chose for the selected unit, whose place, target
  /// or relic the next tap names (M7 Issue 17); null when none is chosen: a
  /// tap on the ground then sends no order.
  final UnitAction? aiming;

  /// Whether the player manages the HQ of the team, and so orders it (HQ-05,
  /// HQ-09).
  final bool managesHq;

  /// The move the player previewed and has not confirmed.
  final PendingMove? pendingMove;

  /// The order other than a move the player prepared and has not confirmed.
  final PendingAction? pendingAction;

  /// Where the host's arrival differs from the preview's, once a confirmed
  /// move is under way.
  final ArrivalNote? arrivalNote;

  /// The section's spare weapons (decision 151).
  final List<String> storedWeapons;

  /// The unit that is the section's storage place, as the host says: its
  /// guild's camp, else its team's HQ (HQ-03, HQ-27).
  final String? storagePlaceId;

  /// How the battle is seen.
  final ViewMode viewMode;

  /// The host's answer to the last order.
  final OrderNotice? notice;

  /// What stopped it for good.
  final StopReason? stopReason;

  /// Whether the host said the battle has ended: its log may be read
  /// (M7.18).
  final bool ended;

  /// Grows with each message of the host.
  final int revision;

  /// The battle time the view is of: when the host's last message came.
  final Duration? viewAt;

  /// The recalls the section's units run: the battle time each is stored, by
  /// unit ID (HQ-32).
  final Map<String, Duration> recalls;

  /// The AP at the battle time now of each unit whose pool the section is
  /// told: its own units and those its team owns (the HQ), by unit ID.
  final Map<String, double> ap;

  /// What storing the selected unit would do at the battle time now (HQ-31,
  /// HQ-32): display only, sending it is `StorageBloc`'s.
  final StorePlan? storePlan;

  /// The bar of the selected unit at the battle time now: its own actions,
  /// each on or off with the refusal the pre-check expects (decision 245).
  /// Empty without a selection.
  final List<ActionSlot> actionBar;

  /// What the map shows while the chosen action is aimed: its range, how far
  /// the AP reach, the valid targets of the section's view and where a pound
  /// lands; null while nothing is aimed.
  final AimOverlay? aimOverlay;

  /// The spare weapons the selected unit's type may use (COMBAT-26), each with
  /// what the client expects of swapping for it.
  final Map<String, PreChecked> swaps;

  /// The rounds a magazine of the selected unit's weapon holds; null without a
  /// selection or a weapon.
  final int? magazine;

  /// The camouflage of the selected unit's type, in metres: what it takes off
  /// an enemy's sight (`camouflage_m`, MAP-51, decision 267); null without a
  /// selection or for a type the bundled data does not have.
  final double? camouflage;

  /// The section's level, its commander level from its XP (UNIT-15); null
  /// before the host sent the section.
  final int? sectionLevel;

  /// How commanders share, from the host's roster (decision 270); null
  /// before the host sent it.
  final RosterSharing? sharing;

  /// The selected teammate commander the player's own commander may share
  /// with now, within reach (decision 270); null otherwise.
  final String? shareWith;

  /// The capture pots of the section's team, by relic ID: only the pots the
  /// host sent, which are the team's own (Q-REL-17).
  final Map<String, RelicPot> pots;

  /// What the chosen action would cost where the pointer is (`hover`); null
  /// when nothing is aimed there.
  final AimHint? hint;

  /// What the selected unit can do at the place the player pressed
  /// (`openPlaceMenu`), until the menu closes.
  final List<PlaceOption> placeOptions;

  /// The place the menu of `placeOptions` was opened at; null while it has
  /// nothing to offer.
  final Position? placeAt;

  /// The type of ground at `placeAt`, when the map says.
  final String? placeTerrain;

  /// The battle, once the host said it has ended: its log may be read.
  final String? battleId;

  /// The units the player's team owns, which no section does: its HQ
  /// (decision 265), sent with no section.
  List<UnitView> get teamUnits => [
    for (final unit in units.values)
      if (team != null && unit.team == team && unit.isTeamOwned) unit,
  ];

  /// Whether the player selects [unit]: one of the section's, or one its
  /// team owns (HQ-09, decision 263).
  bool selects(UnitView unit) =>
      (sectionId != null && unit.sectionId == sectionId) ||
      (team != null && unit.team == team && unit.isTeamOwned);

  /// Whether [unit] is a teammate's: of another section of the player's
  /// team. The player selects it to see it, and never orders it
  /// (decision 270).
  bool isTeammate(UnitView unit) =>
      team != null &&
      unit.team == team &&
      unit.sectionId != null &&
      unit.sectionId != sectionId;

  /// Whether the player orders [unit]: one of the section's, or one its team
  /// owns while the player manages the team's HQ (HQ-05, HQ-09).
  bool orders(UnitView unit) =>
      selects(unit) && (!unit.isTeamOwned || managesHq);

  /// Whether [unit] can act on an order of the player now: one the player
  /// orders, alive and deployed on the field.
  bool canAct(UnitView? unit) =>
      unit != null &&
      orders(unit) &&
      unit.hp > 0 &&
      unit.position != null &&
      unit.private?.place == UnitPlace.deployed;

  /// Where the unit [id] stands, while the section sees it.
  Position? positionOf(String? id) => units[id]?.position;

  /// The AP of the unit [id] at the battle time now, when the section is
  /// told its pool.
  double? apOf(String? id) => ap[id];

  /// The other sections of the player's team that one of the units the
  /// section sees belongs to, by ID: those the HQ can be handed to (HQ-51).
  List<String> get allySections => ({
    for (final unit in units.values)
      if (unit.sectionId case final section?
          when unit.team == team && section != sectionId)
        section,
  }.toList()..sort());

  /// The selected unit, while the section sees it.
  UnitView? get selected => units[selectedId];

  /// Whether a move or an order is prepared and waits for its confirmation.
  bool get awaitsConfirm => pendingMove != null || pendingAction != null;

  /// Whether the selected unit has a move or an order to confirm, or an
  /// arrival to read about.
  bool get hasPendingOrder {
    final id = selectedId;
    if (id == null) return false;
    return pendingMove?.unitId == id ||
        arrivalNote?.unitId == id ||
        pendingAction?.unitId == id;
  }

  /// The target, while the section sees it on the field.
  UnitView? get target => switch (units[targetId]) {
    final unit? when unit.position != null => unit,
    _ => null,
  };

  /// The type of the unit [id] the section sees: what a fire order at it
  /// names.
  String? targetTypeOf(String? id) => units[id]?.unitType;

  /// The unit whose eyes the battle is seen through, while the section has
  /// it; null from above.
  UnitView? get seenFrom => switch (viewMode) {
    FirstPersonMode(:final unitId) => units[unitId],
    TopDownMode() => null,
  };

  /// Whether [unit] can be seen from: one of the section's, alive and on the
  /// field. A stored or carried unit has no view of its own, and a unit the
  /// section no longer sees is gone.
  bool canSeeFrom(UnitView? unit) =>
      unit != null &&
      unit.sectionId == sectionId &&
      unit.hp > 0 &&
      unit.position != null &&
      unit.private?.place == UnitPlace.deployed;

  /// The player's section's units, deployed or stored, in ID order.
  List<UnitView> get sectionUnits {
    final mine = [
      for (final unit in units.values)
        if (unit.sectionId == sectionId) unit,
    ];
    return mine..sort((a, b) => a.unitId.compareTo(b.unitId));
  }

  /// This state with the values given; [selectedId], [aiming], [notice],
  /// [pendingMove], [pendingAction], [arrivalNote] and the values that may
  /// go back to null are functions so that they can be cleared.
  BattleState copyWith({
    BattleStatus? status,
    Map<String, UnitView>? units,
    List<RelicView>? relics,
    String? team,
    String? sectionId,
    String? weather,
    List<Cell>? destroyed,
    String? Function()? selectedId,
    String? Function()? targetId,
    UnitAction? Function()? aiming,
    bool? managesHq,
    PendingMove? Function()? pendingMove,
    PendingAction? Function()? pendingAction,
    ArrivalNote? Function()? arrivalNote,
    List<String>? storedWeapons,
    String? Function()? storagePlaceId,
    ViewMode? viewMode,
    OrderNotice? Function()? notice,
    StopReason? stopReason,
    bool? ended,
    int? revision,
    Duration? viewAt,
    Map<String, Duration>? recalls,
    Map<String, double>? ap,
    StorePlan? Function()? storePlan,
    List<ActionSlot>? actionBar,
    AimOverlay? Function()? aimOverlay,
    Map<String, PreChecked>? swaps,
    int? Function()? magazine,
    double? Function()? camouflage,
    int? Function()? sectionLevel,
    RosterSharing? Function()? sharing,
    String? Function()? shareWith,
    Map<String, RelicPot>? pots,
    AimHint? Function()? hint,
    List<PlaceOption>? placeOptions,
    Position? Function()? placeAt,
    String? Function()? placeTerrain,
    String? Function()? battleId,
  }) => BattleState(
    status: status ?? this.status,
    units: units ?? this.units,
    relics: relics ?? this.relics,
    team: team ?? this.team,
    sectionId: sectionId ?? this.sectionId,
    weather: weather ?? this.weather,
    destroyed: destroyed ?? this.destroyed,
    selectedId: selectedId == null ? this.selectedId : selectedId(),
    targetId: targetId == null ? this.targetId : targetId(),
    aiming: aiming == null ? this.aiming : aiming(),
    managesHq: managesHq ?? this.managesHq,
    pendingMove: pendingMove == null ? this.pendingMove : pendingMove(),
    pendingAction: pendingAction == null ? this.pendingAction : pendingAction(),
    arrivalNote: arrivalNote == null ? this.arrivalNote : arrivalNote(),
    storedWeapons: storedWeapons ?? this.storedWeapons,
    storagePlaceId: storagePlaceId == null
        ? this.storagePlaceId
        : storagePlaceId(),
    viewMode: viewMode ?? this.viewMode,
    notice: notice == null ? this.notice : notice(),
    stopReason: stopReason ?? this.stopReason,
    ended: ended ?? this.ended,
    revision: revision ?? this.revision,
    viewAt: viewAt ?? this.viewAt,
    recalls: recalls ?? this.recalls,
    ap: ap ?? this.ap,
    storePlan: storePlan == null ? this.storePlan : storePlan(),
    actionBar: actionBar ?? this.actionBar,
    aimOverlay: aimOverlay == null ? this.aimOverlay : aimOverlay(),
    swaps: swaps ?? this.swaps,
    magazine: magazine == null ? this.magazine : magazine(),
    camouflage: camouflage == null ? this.camouflage : camouflage(),
    sharing: sharing == null ? this.sharing : sharing(),
    shareWith: shareWith == null ? this.shareWith : shareWith(),
    sectionLevel: sectionLevel == null ? this.sectionLevel : sectionLevel(),
    pots: pots ?? this.pots,
    hint: hint == null ? this.hint : hint(),
    placeOptions: placeOptions ?? this.placeOptions,
    placeAt: placeAt == null ? this.placeAt : placeAt(),
    placeTerrain: placeTerrain == null ? this.placeTerrain : placeTerrain(),
    battleId: battleId == null ? this.battleId : battleId(),
  );

  @override
  List<Object?> get props => [
    status,
    units,
    relics,
    team,
    sectionId,
    weather,
    destroyed,
    selectedId,
    targetId,
    aiming,
    managesHq,
    pendingMove,
    pendingAction,
    arrivalNote,
    storedWeapons,
    storagePlaceId,
    viewMode,
    notice,
    stopReason,
    ended,
    revision,
    viewAt,
    recalls,
    ap,
    storePlan,
    actionBar,
    aimOverlay,
    swaps,
    magazine,
    camouflage,
    sectionLevel,
    sharing,
    shareWith,
    pots,
    hint,
    placeOptions,
    placeAt,
    placeTerrain,
    battleId,
  ];
}
