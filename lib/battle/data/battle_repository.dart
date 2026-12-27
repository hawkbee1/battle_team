import 'dart:async';

import 'package:battle_client/battle_client.dart';
import 'package:battle_protocol/battle_protocol.dart';
import 'package:battle_team/battle/data/battle_settings.dart';
import 'package:battle_team/battle/data/battle_snapshot.dart';
import 'package:battle_team/battle/data/connection_status.dart';
import 'package:battle_team/battle/data/stop_reason.dart';

/// A message of the host, with the section's view once it is applied and the
/// player's team (null before the host seated it).
typedef HostUpdate = ({HostMessage message, HeldView view, String? team});

/// {@template battle_repository}
/// The data the battle screen lives on, for one battle: over the
/// `BattleClient` it is given (`appwriteBattleClient`), which finds the
/// battle's host and keeps the section's view, it shows the screen what it
/// needs: [connection], [snapshots], the host's
/// answers to [send], the battle time and the AP between updates. The cubit
/// above it never sees the client (Adapter over `battle_client` and
/// `appwrite_api_client`).
///
/// The account is already signed in (`AuthenticationRepository`), and the app
/// sends no `EnterBattle`: the host logs the player in on the socket when it
/// signs in (decision 220), so the repository has no call for it.
///
/// The host checks every order (decision 3, stack decision 8): the
/// repository checks nothing. A repository serves one session: [start] it
/// once, [close] it when the screen goes (`BattleRepositoryFactory` makes a
/// new one for the next battle or sign-in).
/// {@endtemplate}
class BattleRepository {
  /// {@macro battle_repository}
  new({required this._settings, required this._client});

  final BattleSettings _settings;
  final BattleClient _client;

  /// The battle's map, in the app's assets.
  String get mapId => _settings.mapId;

  /// The battle.
  String get battleId => _settings.battleId;

  /// Once the host says the battle has ended (`BattleEnded`, which every
  /// section learns): its players may read its log (M7.18). A stream of its
  /// own on each call, to listen to once; nothing is replayed.
  Stream<void> get ended => _client.messages.where(
    (message) =>
        message is TickUpdate &&
        message.events.any((event) => event is BattleEnded),
  );

  /// Each change of [connection]'s status, from the next one on.
  Stream<ConnectionStatus> get connection => _client.statuses.map(
    (status) => switch (status) {
      ClientStatus.idle ||
      ClientStatus.connecting => ConnectionStatus.connecting,
      ClientStatus.signedIn => ConnectionStatus.connected,
      ClientStatus.waiting => ConnectionStatus.lost,
      ClientStatus.stopped => ConnectionStatus.stopped,
    },
  );

  /// A page of the section's battle log so far, from the line [from] on
  /// (decision 249), cut by the host to what the section learned; null when
  /// the socket is lost before the host answers.
  Future<LogReply?> requestLog(int from) => _client.requestLog(from: from);

  /// The section's view after each message of the host.
  Stream<BattleSnapshot> get snapshots => _client.messages.map((_) {
    final view = _client.view;
    final seat = _client.seat;
    return BattleSnapshot(
      units: Map.of(view.units),
      relics: view.relics.values.toList(),
      section: view.section,
      recalls: Map.of(view.recalls),
      roster: view.roster,
      team: seat?.team,
      sectionId: seat?.sectionId,
      weather: view.weather,
      world: view.world,
      worldVersion: view.worldVersion,
      hold: view.hold,
      managesHq: seat != null && view.manager == seat.accountId,
      at: _client.battleTime,
    );
  });

  /// The relic alerts the host sends (RELIC-10, decision 233): at once when
  /// the section's team loses a relic, and on connecting for those it missed.
  /// The host sends each only to the team that lost the relic. A stream of its
  /// own on each call, to listen to once; nothing is replayed.
  Stream<RelicAlert> get alerts => _client.messages
      .where((message) => message is RelicAlert)
      .cast<RelicAlert>();

  /// Each message of the host, with the section's view once it is applied
  /// and the player's team: what the shots and the sounds are made of. A
  /// stream of its own on each call, to listen to once; nothing is replayed.
  Stream<HostUpdate> get updates => _client.messages.map(
    (message) =>
        (message: message, view: _client.view, team: _client.seat?.team),
  );

  /// Why the connection stopped for good: the host's last word or the
  /// lasting refusal to give its address. Null while it runs, and when the
  /// repository itself was closed.
  StopReason? get stopReason =>
      switch ((_client.stoppedBy, _client.lookupRefused)) {
        (final HostMessage message?, _) => StopReason.ofMessage(message),
        (_, final HostLookupException refused?) => StopReason.ofLookup(refused),
        _ => null,
      };

  /// The battle time now, as the client shows it; null before the host's
  /// first message.
  Duration? get battleTime => _client.battleTime;

  /// The AP of [ap] now, between the host's updates (stack decision 8).
  double? apNow(ApView ap) => _client.apNow(ap);

  /// Connects: finds the host, signs in to it and keeps the view until the
  /// connection stops. Listen to [connection] and [snapshots] first.
  void start() => _client.start();

  /// Sends [order]; completes with the host's refusal code, or null when
  /// the host accepted it.
  ///
  /// Throws when the connection never signed in or has stopped.
  Future<String?> send(Order order) async {
    _sent.add(order);
    try {
      final refusal = (await _client.send(order)).refusal;
      if (refusal != null) _refused.add(order);
      return refusal;
    } on Object {
      _refused.add(order);
      rethrow;
    }
  }

  final _sent = StreamController<Order>.broadcast(sync: true);
  final _refused = StreamController<Order>.broadcast(sync: true);

  /// Each order, as it goes out, before the host answers. Nothing is
  /// replayed.
  Stream<Order> get sentOrders => _sent.stream;

  /// Each order the host refused, or that failed to go out. Nothing is
  /// replayed.
  Stream<Order> get refusedOrders => _refused.stream;

  /// Stops for good; an order still unanswered fails.
  Future<void> close() async {
    await _client.close();
    await _sent.close();
    await _refused.close();
  }
}
