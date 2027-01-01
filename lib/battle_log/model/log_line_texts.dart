import 'package:battle_stats/battle_stats.dart';
import 'package:battle_team/l10n/l10n.dart';
import 'package:battle_team/names/names.dart';
import 'package:intl/intl.dart';

/// {@template log_line_texts}
/// The words of a battle log's line in the player's language: when, whose
/// section, the unit, the action and its results (M7.18). Pure: the widgets
/// only lay them out.
/// {@endtemplate}
class LogLineTexts {
  /// {@macro log_line_texts}
  const new(
    this.l10n, {
    required this.locale,
    required this.ownSectionId,
    this.names = const BattleNames(),
  });

  /// The app's strings.
  final AppLocalizations l10n;

  /// The language, for the dates.
  final String locale;

  /// The section whose log this is.
  final String ownSectionId;

  /// The names of the battle's units (decision 260).
  final BattleNames names;

  /// What the line shows, cell by cell, the empty ones left out.
  List<String> cells(LogLine line) => [
    for (final text in [
      time(line),
      section(line),
      unit(line),
      action(line),
      ...results(line),
    ])
      if (text.isNotEmpty) text,
  ];

  /// [lines] as they paste in another app: one row of text a line.
  String copyOf(List<LogLine> lines) =>
      lines.map((line) => cells(line).join(' · ')).join('\n');

  /// When: the local date and time, or the battle time for a log with no
  /// start time.
  String time(LogLine line) => switch (line.time) {
    final DateTime time => DateFormat.yMd(
      locale,
    ).add_Hms().format(time.toLocal()),
    null => clock(line.at),
  };

  /// Whose section: its player's name, never an account (UNIT-32), marked
  /// when it is the player's own; empty for what concerns no section.
  String section(LogLine line) {
    if (line.sectionId == null) return '';
    final name = switch (line.player) {
      final String player when player.isNotEmpty => player,
      _ => l10n.battleLogNoName,
    };
    return line.sectionId == ownSectionId ? l10n.battleLogYou(name) : name;
  }

  /// The unit: its name and its type's (decision 260); empty for none.
  String unit(LogLine line) => switch ((line.unitType, line.unitId)) {
    (final String type, final String id) => l10n.unitNamed(
      _unitName(line, id),
      l10n.unitTypeName(type),
    ),
    (null, final String id) => _unitName(line, id),
    _ => '',
  };

  String _unitName(LogLine line, String unitId) =>
      names.unitName(line.sectionId ?? '', unitId);

  /// What was ordered; empty for what happened on its own.
  String action(LogLine line) => switch (line.action) {
    final LogAction action => l10n.battleLogOrder(
      action.kind,
      action.target ?? '',
    ),
    null => '',
  };

  /// What came of it, one text a result.
  List<String> results(LogLine line) => line.results.map(result).toList();

  /// One result in words.
  String result(LogResult result) => switch (result) {
    LogResult(kind: 'hit', damage: final damage?) => l10n.battleLogImpact(
      result.subject ?? '',
      _hp(damage),
      result.detail ?? '',
    ),
    LogResult(kind: 'hit' || 'missed' || 'fired_unknown') => l10n.battleLogShot(
      switch (result.kind) {
        'hit' => 'hit',
        'missed' => 'missed',
        _ => 'unknown',
      },
      l10n.battleWeapon(result.subject ?? ''),
    ),
    LogResult(kind: 'hit_by_unseen') => l10n.battleLogUnseenHit(
      _hp(result.damage ?? 0),
      result.detail ?? '',
    ),
    LogResult(kind: 'moving') => l10n.battleLogMoving(result.detail ?? ''),
    LogResult(kind: 'stopped') => l10n.battleLogStopped(result.detail ?? ''),
    LogResult(kind: 'refused') => l10n.battleLogRefused(
      l10n.battleRefusal(result.detail ?? ''),
    ),
    LogResult(kind: 'waiting') => l10n.battleLogWaiting(result.detail ?? ''),
    LogResult(kind: 'capturing') => l10n.battleLogCapturing(
      result.subject ?? '',
    ),
    LogResult(kind: 'captured') => l10n.battleLogCaptured(
      result.subject ?? '',
      result.detail ?? '',
    ),
    _ => l10n.battleLogEvent(result.kind),
  };

  static String _hp(double damage) => damage.toStringAsFixed(0);

  /// A battle time as hours, minutes and seconds.
  static String clock(Duration time) =>
      '${time.inHours}:${(time.inMinutes % 60).toString().padLeft(2, '0')}:'
      '${(time.inSeconds % 60).toString().padLeft(2, '0')}';
}
