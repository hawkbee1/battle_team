import 'dart:async';
import 'dart:math' as math;

import 'package:appwrite_api_client/appwrite_api_client.dart';
import 'package:battle_client/battle_client.dart';
import 'package:battle_protocol/battle_protocol.dart';
import 'package:battle_team/battle/data/battle_settings.dart';
import 'package:battle_team/battle/data/battle_snapshot.dart';
import 'package:battle_team/battle/data/connection_status.dart';
import 'package:battle_team/battle/shots/shot_effect.dart';
import 'package:battle_team/battle/shots/shot_effects.dart';
import 'package:battle_team/battle/sounds/sound_cue.dart';
import 'package:battle_team/battle/sounds/sound_cues.dart';

/// {@template battle_repository}
/// The data the battle screen lives on, for one battle: it builds the
/// `BattleClient` that finds the battle's host with a fresh JWT of the
/// signed-in account each time and keeps the section's view, and shows the
/// screen what it needs of both: [connection], [snapshots], the host's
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
  ///
  /// [transport], [address], [clock] and [random] are the ports of the
  /// client; tests replace them. By default the host's address comes from
  /// Appwrite's `bt_battle_host` function.
  new({
    required BattleSettings settings,
    required AppwriteApiClient apiClient,
    Transport transport = const WebSocketTransport(),
    Future<Uri> Function(Credential credential)? address,
    Clock clock = const SystemClock(),
    math.Random? random,
  }) : _settings = settings,
       _client = BattleClient(
         battleId: settings.battleId,
         transport: transport,
         address: address ?? _hostAddress(settings),
         credential: () async => Credential.jwt(await apiClient.createJwt()),
         clock: clock,
         random: random ?? math.Random.secure(),
       );

  final BattleSettings _settings;
  final BattleClient _client;

  static Future<Uri> Function(Credential credential) _hostAddress(
    BattleSettings settings,
  ) {
    final finder = AppwriteHostFinder(
      endpoint: Uri.parse(settings.endpoint),
      project: settings.projectId,
    );
    return (credential) => finder.socketOf(settings.battleId, credential);
  }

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
      hqs: view.hqs.values.toList(),
      relics: view.relics.values.toList(),
      section: view.section,
      recalls: Map.of(view.recalls),
      hqArrivals: Map.of(view.hqArrivals),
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

  /// The shots the section sees, after each update of the host: the effects
  /// to draw for a moment (Observer; `ShotEffects` cuts them down to what the
  /// section was told, decisions 234 and 237). A stream of its own on each
  /// call, to listen to once, as [snapshots]; nothing is replayed.
  Stream<List<ShotEffect>> get shots {
    final effects = ShotEffects();
    return _client.messages
        .map((message) => effects.of(message, _client.view))
        .where((effects) => effects.isNotEmpty);
  }

  /// The sounds the section hears, after each update of the host: the shots,
  /// the injuries and the deaths of the effects of [shots], the units that set
  /// off, and the end of the battle for the player's team (`SoundCues`). A
  /// stream of its own on each call, to listen to once; nothing is replayed.
  Stream<List<SoundCue>> get sounds {
    final effects = ShotEffects();
    return _client.messages
        .map(
          (message) => const SoundCues().of(
            message,
            _client.view,
            effects.of(message, _client.view),
            team: _client.seat?.team,
          ),
        )
        .where((cues) => cues.isNotEmpty);
  }

  /// Why the connection stopped for good: the host's last word or the
  /// lasting refusal to give its address. Null while it runs, and when the
  /// repository itself was closed.
  String? get stopReason =>
      switch ((_client.stoppedBy, _client.lookupRefused)) {
        (final HostMessage message?, _) => '$message',
        (_, final HostLookupException refused?) => refused.code,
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
