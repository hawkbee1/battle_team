/// A column of the battle log, which its lines can be ordered by (M7.19).
enum LogColumn {
  /// Date and time.
  time,

  /// The section, by its player's name.
  section,

  /// The unit.
  unit,

  /// What was ordered.
  action,

  /// What came of it.
  result,
}
