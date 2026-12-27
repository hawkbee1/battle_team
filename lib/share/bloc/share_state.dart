part of 'share_bloc.dart';

/// {@template share_notice}
/// The answer to the last order of the share menu: the host's, or the
/// pre-check's when it expected a refusal and the order was not sent.
/// {@endtemplate}
class ShareNotice extends Equatable {
  /// {@macro share_notice}
  const new({required this.order, required this.item, this.refusal});

  /// The order, as a word: `send_unit` or `transfer_money`.
  final String order;

  /// What was sent: a unit ID or an amount.
  final String item;

  /// Why it was refused; null when the host accepted it.
  final String? refusal;

  @override
  List<Object?> get props => [order, item, refusal];
}

/// {@template share_state}
/// What the share menu shows (decision 270): how commanders share, the
/// section's money and units, the receiver, what the client expects of
/// sending each unit, and the answer to the last order. Everything is the
/// section's own view (decision 237).
/// {@endtemplate}
class ShareState extends Equatable {
  /// {@macro share_state}
  const new({
    this.sharing,
    this.section,
    this.units = const {},
    this.sectionId,
    this.receiverId,
    this.notice,
    this.unitChecks = const {},
    this.fees = const {},
    this.amount = const ShareAmount.pure(),
  });

  /// How commanders share, from the host's roster; null until it came.
  final RosterSharing? sharing;

  /// The section's own state: its money.
  final SectionPrivate? section;

  /// The units the section sees, by ID.
  final Map<String, UnitView> units;

  /// The player's section.
  final String? sectionId;

  /// The commander the menu sends to; null while it is closed.
  final String? receiverId;

  /// The answer to the last order; null before any.
  final ShareNotice? notice;

  /// What the client expects of sending each unit of [candidates], by ID.
  final Map<String, PreChecked> unitChecks;

  /// What sending each unit of [candidates] costs, in w€, by ID (ECO-24);
  /// none before the host's roster.
  final Map<String, int> fees;

  /// The amount of money typed.
  final ShareAmount amount;

  /// The receiver, while the section sees him.
  UnitView? get receiver => units[receiverId];

  /// The section's own units, by ID.
  List<UnitView> get ownUnits => [
    for (final unit in units.values)
      if (unit.sectionId == sectionId && unit.private != null) unit,
  ]..sort((a, b) => a.unitId.compareTo(b.unitId));

  /// The section's units the menu lists: all but its commander, who stands
  /// for it ([leads]).
  List<UnitView> candidates(bool Function(UnitView unit) leads) => [
    for (final unit in ownUnits)
      if (!leads(unit)) unit,
  ];

  /// This state with the values given; [sharing], [receiverId] and [notice]
  /// are functions so that they can be cleared.
  ShareState copyWith({
    RosterSharing? Function()? sharing,
    SectionPrivate? section,
    Map<String, UnitView>? units,
    String? sectionId,
    String? Function()? receiverId,
    ShareNotice? Function()? notice,
    Map<String, PreChecked>? unitChecks,
    Map<String, int>? fees,
    ShareAmount? amount,
  }) => ShareState(
    sharing: sharing == null ? this.sharing : sharing(),
    section: section ?? this.section,
    units: units ?? this.units,
    sectionId: sectionId ?? this.sectionId,
    receiverId: receiverId == null ? this.receiverId : receiverId(),
    notice: notice == null ? this.notice : notice(),
    unitChecks: unitChecks ?? this.unitChecks,
    fees: fees ?? this.fees,
    amount: amount ?? this.amount,
  );

  @override
  List<Object?> get props => [
    sharing,
    section,
    units,
    sectionId,
    receiverId,
    notice,
    unitChecks,
    fees,
    amount,
  ];
}
