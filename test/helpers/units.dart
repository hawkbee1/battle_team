import 'package:battle_protocol/battle_protocol.dart';

/// The battle time the unit builders' AP pools are dated at.
const unitsNow = Duration(hours: 1);

/// A unit of the blue section on the field (or elsewhere, by [place]) at [x]
/// and [y] metres east and south, with its [weapon], [rounds] in the magazine
/// and [ap] of 30 AP at 1 AP an hour, dated at [unitsNow].
UnitView ownUnit(
  String id, {
  String type = 'soldier',
  String? weapon = 'rifle',
  double x = 100,
  double y = 100,
  int rounds = 10,
  double ap = 30,
  double xp = 0,
  int? level = 1,
  UnitPlace place = UnitPlace.deployed,
  String sectionId = 's-blue',
  List<WaitingOrder> waiting = const [],
}) => UnitView(
  unitId: id,
  unitType: type,
  sectionId: sectionId,
  team: 'blue',
  hp: 100,
  maxHp: 100,
  position: place == UnitPlace.deployed ? Position.metres(x, y, 0) : null,
  weapon: weapon,
  level: level,
  private: UnitPrivate(
    sightRangeM: 60,
    place: place,
    ap: ApView(value: ap, at: unitsNow, perHour: 1, max: 30),
    morale: 50,
    rounds: rounds,
    xpEarned: xp,
    xpUnspent: 0,
    waiting: waiting,
  ),
);

/// A red unit the blue section sees at [x] and [y] metres: by default 20 m
/// east of [ownUnit]'s, within the rifle's 30 m (decision 266).
UnitView redUnit(
  String id, {
  String type = 'soldier',
  double x = 120,
  double y = 100,
  bool flying = false,
}) => UnitView(
  unitId: id,
  unitType: type,
  sectionId: 's-red',
  team: 'red',
  hp: 100,
  maxHp: 100,
  position: Position.metres(x, y, 0),
  flying: flying,
  weapon: 'rifle',
);

/// The HQ of [team] at [x] and [y] metres, by default 20 m east of
/// [ownUnit]'s: a unit its team owns, of no section (decision 265), as an
/// enemy section sees it.
UnitView hqUnit(String team, {double x = 120, double y = 100}) => UnitView(
  sectionId: null,
  unitId: 'hq-$team',
  unitType: 'hq',
  team: team,
  hp: 200,
  maxHp: 200,
  position: Position.metres(x, y, 0),
);

/// A relic at [x] and [y] metres, with the capture pot of the section's team
/// when [capture] is given.
RelicView relicAt(
  double x,
  double y, {
  String id = 'relic-1',
  String? owner,
  CaptureView? capture,
}) => RelicView(
  relicId: id,
  position: Position.metres(x, y, 0),
  owner: owner,
  capture: capture,
);
