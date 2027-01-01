import 'dart:async';

import 'package:battle_client/battle_client.dart';
import 'package:battle_map/battle_map.dart';
import 'package:battle_protocol/battle_protocol.dart';
import 'package:battle_rules/battle_rules.dart'
    show drawnSectionName, drawnUnitName;
import 'package:battle_stats/battle_stats.dart' show LogLine, encodeLogLines;
import 'package:battle_team/alerts/bloc/alerts_bloc.dart';
import 'package:battle_team/alerts/widgets/status_strip.dart';
import 'package:battle_team/authentication/authentication.dart';
import 'package:battle_team/battle/battle.dart';
import 'package:battle_team/battle/data/map_assets.dart';
import 'package:battle_team/battle/data/unit_bodies.dart';
import 'package:battle_team/battle/effects/bloc/battle_effects_bloc.dart';
import 'package:battle_team/battle/orders/action_bar.dart';
import 'package:battle_team/battle/orders/place_menu.dart';
import 'package:battle_team/battle/orders/unit_action.dart';
import 'package:battle_team/battle/widgets/active_unit_display.dart';
import 'package:battle_team/battle/widgets/phone_menu.dart';
import 'package:battle_team/battle/widgets/phone_order_status.dart';
import 'package:battle_team/battle/widgets/side_panel.dart';
import 'package:battle_team/battle/widgets/unit_action_bar.dart';
import 'package:battle_team/battle/world/battle_camera.dart';
import 'package:battle_team/battle/world/battle_space.dart';
import 'package:battle_team/battle/world/first_person_camera.dart';
import 'package:battle_team/battle/world/top_down_camera.dart';
import 'package:battle_team/battle_log/battle_log.dart';
import 'package:battle_team/clock/bloc/battle_clock_bloc.dart';
import 'package:battle_team/fog/bloc/fog_bloc.dart';
import 'package:battle_team/l10n/l10n.dart';
import 'package:battle_team/names/names.dart';
import 'package:battle_team/settings/cubit/settings_cubit.dart';
import 'package:battle_team/settings/data/key_bindings.dart';
import 'package:battle_team/settings/view/settings_page.dart';
import 'package:battle_team/shop/bloc/shop_bloc.dart';
import 'package:battle_team/storage/bloc/storage_bloc.dart';
import 'package:bloc_test/bloc_test.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:vector_math/vector_math.dart' show Vector3, degrees2Radians;

import '../../helpers/clipboard.dart';
import '../../helpers/clock.dart';
import '../../helpers/close_after.dart';
import '../../helpers/dialogs.dart';
import '../../helpers/fake_host.dart';
import '../../helpers/fake_world.dart';
import '../../helpers/fog.dart';
import '../../helpers/l10n.dart';
import '../../helpers/log_capture.dart';
import '../../helpers/mocks.dart';
import '../../helpers/names.dart';
import '../../helpers/real_battle.dart';
import '../../helpers/settings.dart';
import '../../helpers/shop_bloc.dart';
import '../../helpers/storage_bloc.dart';

/// The battle cubit, mocked: its state is the one a test gives, with what the
/// real cubit adds at the battle time now (the AP, the action bar, what
/// storing the selected unit does) as the test sets them here.
class _MockBattleBloc extends MockCubit<BattleState> implements BattleBloc {
  /// The AP of each of the section's units and of its HQ; null: unknown.
  double? ap = 30;

  /// The action bar of the selected unit.
  List<ActionSlot> slots = const [];

  /// What storing the selected unit would do.
  StorePlan? storePlan;

  @override
  BattleState get state {
    final given = super.state;
    final ap = this.ap;
    return given.copyWith(
      ap: {
        if (ap != null) ...{
          for (final unit in given.sectionUnits) unit.unitId: ap,
          // The team's HQ, when the section is told its pool.
          for (final unit in given.teamUnits)
            if (unit.private != null) unit.unitId: ap,
        },
      },
      // The bar of a unit the team owns (the HQ) is the state's own.
      actionBar: switch (given.selected) {
        null => const [],
        final unit when unit.sectionId == null => given.actionBar,
        _ => slots,
      },
      storePlan: () => storePlan,
    );
  }
}

/// An enemy 20 m west of the commander, on screen from above and clear of the
/// side panel on the right.
const _enemyNearby = UnitView(
  unitId: 'r-1',
  unitType: 'soldier',
  sectionId: 's-red',
  team: 'red',
  hp: 100,
  maxHp: 100,
  position: Position(48500, 5500, 3000),
);

/// The bar of a unit with the actions the tests press.
const _slots = [
  ActionSlot(UnitAction.move),
  ActionSlot(UnitAction.fire),
  ActionSlot(UnitAction.view),
  ActionSlot(UnitAction.store),
];

const _playing = BattleState(
  status: BattleStatus.playing,
  units: {'c-1': blueCommander, 'r-1': redSoldier},
  team: 'blue',
  sectionId: 's-blue',
);

/// The section's commander 100 m from the north-west corner, and a soldier of
/// the section 50 m north of it: seen from the commander's eyes facing north,
/// the soldier is ahead.
final UnitView _eyesCommander = UnitView(
  unitId: 'c-1',
  unitType: 'commander',
  sectionId: 's-blue',
  team: 'blue',
  hp: 200,
  maxHp: 200,
  position: const Position(100000, 100000, 3000),
  private: blueCommander.private,
);

final UnitView _eyesSoldier = UnitView(
  unitId: 's-2',
  unitType: 'soldier',
  sectionId: 's-blue',
  team: 'blue',
  hp: 100,
  maxHp: 100,
  position: const Position(100000, 50000, 3000),
  private: blueCommander.private,
);

final BattleState _fromAbove = _playing.copyWith(
  units: {'c-1': _eyesCommander, 's-2': _eyesSoldier, 'r-1': redSoldier},
  selectedId: () => 'c-1',
);

final BattleState _fromCommander = _fromAbove.copyWith(
  viewMode: const FirstPersonMode('c-1'),
);

class _MockNamesCubit extends MockCubit<NamesState> implements NamesCubit;

void main() {
  late MapData map;
  late UnitBodies bodies;

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    map = await loadMapAsset(rootBundle, 'saint_lo_1km');
    bodies = await loadUnitBodies(rootBundle);
    registerFallbackValue(Direction.of(1, 0, 0));
    registerFallbackValue(const Position(0, 0, 0));
    registerFallbackValue(blueCommander);
    registerFallbackValue(UnitAction.move);
    registerFallbackValue(const StoredNow());
    registerFallbackValue(const AimPoint());
    registerFallbackValue(
      const PlaceOption(action: UnitAction.move, point: AimPoint()),
    );
  });

  group(BattleView, () {
    late _MockBattleBloc cubit;
    late FakeWorld world;
    late void Function(double) tick;
    late BattleCamera sceneCamera;
    late StreamController<BattleState> states;
    late StreamController<BattleSnapshot> snapshots;
    late StorageBloc storage;
    late ShopBloc shop;
    late FogBloc fog;
    late MockBattleEffectsBloc effects;
    late AlertsBloc alerts;
    late SettingsCubit settings;

    setUp(() {
      settings = realSettings();
      snapshots = StreamController<BattleSnapshot>.broadcast(sync: true);
      addTearDown(snapshots.close);
      storage = storageBloc(snapshots.stream);
      addTearDown(storage.close);
      shop = shopBloc(snapshots.stream);
      addTearDown(shop.close);
      fog = fogBloc(snapshots.stream);
      closeAfter(fog);
      alerts = alertsBloc(snapshots.stream);
      addTearDown(alerts.close);
      cubit = _MockBattleBloc();
      world = FakeWorld(map);
      states = StreamController<BattleState>.broadcast();
      addTearDown(states.close);
      when(() => cubit.state).thenReturn(_playing);
      when(() => cubit.stream).thenAnswer((_) => states.stream);
      // These tests are about the view: no shot comes.
      effects = MockBattleEffectsBloc();
      whenListen(
        effects,
        const Stream<BattleEffectsState>.empty(),
        initialState: const BattleEffectsState(),
      );
    });

    Future<void> pump(
      WidgetTester tester, {
      Locale? locale,
      UnitBodies? unitBodies,
      AuthenticationBloc? authentication,
      BattleEntryCubit? entry,
      BattleLogRepository? logs,
      BattleRepository? repository,
      NamesCubit? names,
    }) async {
      await tester.pumpWidget(
        BlocProvider<SettingsCubit>.value(
          value: settings,
          child: MultiRepositoryProvider(
            providers: [
              RepositoryProvider<BattleLogRepository>.value(
                value: logs ?? MockBattleLogRepository(),
              ),
              RepositoryProvider<NamesRepository>.value(
                value: namesRepository(),
              ),
            ],
            child: RepositoryProvider<BattleRepository>.value(
              value: repository ?? MockBattleRepository(),
              child: MaterialApp(
                locale: locale,
                localizationsDelegates: appLocalizationsDelegates,
                supportedLocales: AppLocalizations.supportedLocales,
                home: MultiBlocProvider(
                  providers: [
                    BlocProvider<StorageBloc>.value(value: storage),
                    BlocProvider<ShopBloc>.value(value: shop),
                    BlocProvider<FogBloc>.value(value: fog),
                    BlocProvider<AlertsBloc>.value(value: alerts),
                    BlocProvider<BattleEffectsBloc>.value(value: effects),
                    BlocProvider<BattleBloc>.value(value: cubit),
                    BlocProvider<NamesCubit>.value(
                      value: names ?? namesCubit(),
                    ),
                    BlocProvider<BattleClockBloc>.value(
                      value: clockAt(const Duration(hours: 1)),
                    ),
                    if (authentication != null)
                      BlocProvider<AuthenticationBloc>.value(
                        value: authentication,
                      ),
                    if (entry != null)
                      BlocProvider<BattleEntryCubit>.value(value: entry),
                  ],
                  // In a Scaffold, as `BattlePage` puts it.
                  child: Scaffold(
                    body: BattleView(
                      battleName: 'saint_lo_1km',
                      map: map,
                      bodies: unitBodies ?? bodies,
                      world: world,
                      sceneBuilder: (context, world, camera, onTick) {
                        tick = onTick;
                        sceneCamera = camera;
                        return const SizedBox.expand();
                      },
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
    }

    /// The cubit now holds [state]: the view hears of it and rebuilds.
    Future<void> show(WidgetTester tester, BattleState state) async {
      when(() => cubit.state).thenReturn(state);
      states.add(cubit.state);
      // The stream reaches the view's listener after the frame that was
      // pumped, so the rebuild it asks for needs a second one.
      await tester.pump();
      await tester.pump();
    }

    /// The storage cubit hears of [units], far from any portal, and the
    /// view rebuilds.
    Future<void> storageSees(
      WidgetTester tester,
      Map<String, UnitView> units,
    ) async {
      snapshots.add(
        BattleSnapshot(
          units: units,
          relics: const [],
          section: const SectionPrivate(money: 0, xp: 0),
          team: 'blue',
          sectionId: 's-blue',
        ),
      );
      // The cubit lives in the real zone: let its stream deliver.
      await tester.runAsync(pumpEventQueue);
      await tester.pump();
    }

    /// What the last tap sent the bloc: the pick under it.
    BattleTapped lastTap() =>
        verify(() => cubit.add(captureAny(that: isA<BattleTapped>())))
                .captured
                .last
            as BattleTapped;

    /// Where [unitId] shows, with the camera the view starts with: on the
    /// section's units, 120 m away.
    Offset onScreen(WidgetTester tester, String unitId) {
      final commander = world.drawn['c-1']!;
      final camera = TopDownCamera(target: commander, distance: 120);
      final size = tester.getSize(find.byType(BattleView));
      return camera
          .view(size)
          .project(world.drawn[unitId]! + Vector3(0, 3, 0))!;
    }

    testWidgets('shows the world again only when what it draws changed', (
      tester,
    ) async {
      await pump(tester);
      final shows = world.shows;

      await show(
        tester,
        cubit.state.copyWith(
          notice: () => const OrderNotice(order: 'move', unitId: 'c-1'),
          ap: const {'c-1': 3},
        ),
      );
      expect(world.shows, equals(shows));

      await show(tester, cubit.state.copyWith(selectedId: () => 'c-1'));
      expect(world.shows, equals(shows + 1));
    });

    testWidgets('MAP-09 hands the world the destroyed cells each time the '
        'delta layer changed, and only then', (tester) async {
      await pump(tester);
      expect(world.destroyed, [isEmpty]);

      const cells = [Cell(4, 5), Cell(5, 5)];
      final destroyed = cubit.state.copyWith(destroyed: cells);
      await show(tester, destroyed);
      await show(tester, destroyed.copyWith(selectedId: () => null));

      expect(world.destroyed, [isEmpty, cells]);
    });

    testWidgets('M7.1 shows where it stands and its help', (tester) async {
      when(() => cubit.state)
          .thenReturn(_playing.copyWith(stopReason: StopReason.notRunning));
      await pump(tester);

      expect(find.textContaining('In battle'), findsOneWidget);
      expect(find.textContaining('blue · s-blue'), findsOneWidget);
      expect(
        find.textContaining(tester.l10n.battleStopReason('notRunning')),
        findsOneWidget,
      );
      expect(find.textContaining('Drag to pan'), findsOneWidget);
      expect(world.drawn.keys, unorderedEquals(['c-1', 'r-1']));
    });

    testWidgets("Q-MAP-22 the credits entry shows the map's attribution", (
      tester,
    ) async {
      await pump(tester);
      // The attribution is behind the entry, not on the map.
      expect(find.textContaining('OpenStreetMap'), findsNothing);

      await tester.tap(find.byTooltip(tester.l10n.battleCredits));
      await tester.pumpAndSettle();

      expect(map.spec.attribution, isNotEmpty);
      for (final line in map.spec.attribution) {
        expect(find.textContaining(line), findsOneWidget);
      }

      await tester.tap(find.text(tester.l10n.battleCreditsClose));
      await tester.pumpAndSettle();

      expect(find.textContaining('OpenStreetMap'), findsNothing);
    });

    testWidgets('M7.12 logs out from the battle screen, beside the credits', (
      tester,
    ) async {
      final authentication = MockAuthenticationBloc();
      await pump(tester, authentication: authentication);

      await tester.tap(find.byTooltip(tester.l10n.authenticationLogOut));

      verify(() => authentication.add(const AuthenticationLogOutRequested()))
          .called(1);
    });

    testWidgets('M7.18 once the battle has ended, its log is a tap away', (
      tester,
    ) async {
      final logs = MockBattleLogRepository();
      when(() => logs.read('b-1'))
          .thenAnswer((_) async => (sectionId: 's-1', lines: <LogLine>[]));
      await pump(tester, logs: logs);
      expect(find.byTooltip(tester.l10n.battleLogOpen), findsNothing);

      await show(tester, _playing.copyWith(ended: true, battleId: () => 'b-1'));
      expect(find.textContaining(tester.l10n.battleLogEnded), findsOneWidget);
      await tester.tap(find.byTooltip(tester.l10n.battleLogOpen));
      for (var i = 0; i < 5; i++) {
        await tester.pump(const Duration(milliseconds: 200));
      }

      expect(find.byType(BattleLogPage), findsOneWidget);
      expect(find.text(tester.l10n.battleLogEmpty), findsOneWidget);
    });

    testWidgets('decision 249 during the battle, the log of the section so '
        'far is a tap away, and names its players', (tester) async {
      final repository = MockBattleRepository();
      final logs = MockBattleLogRepository();
      const line = LogLine(
        at: Duration(seconds: 3),
        sectionId: 's-blue',
        player: 'a-1',
        unitId: 'c-1',
        unitType: 'commander',
      );
      when(() => repository.requestLog(0)).thenAnswer(
        (_) async => LogReply(from: 0, total: 1, lines: encodeLogLines([line])),
      );
      when(() => logs.playerNames('b-1', {'a-1'}))
          .thenAnswer((_) async => {'a-1': 'Camille'});
      await pump(tester, logs: logs, repository: repository);

      await show(tester, _playing.copyWith(battleId: () => 'b-1'));
      await tester.tap(find.byTooltip(tester.l10n.battleLogOpen));
      for (var i = 0; i < 5; i++) {
        await tester.pump(const Duration(milliseconds: 200));
      }

      expect(find.byType(BattleLogPage), findsOneWidget);
      expect(find.text('Camille (you)'), findsOneWidget);
      expect(find.textContaining('What your section has seen'), findsOneWidget);
      expect(find.text('a-1'), findsNothing);
    });

    group('UNIT-45 a name not read or not given', () {
      NamesCubit failing(NamesFailureReason reason) {
        final names = _MockNamesCubit();
        whenListen(
          names,
          Stream.value(NamesState(failure: reason)),
          initialState: const NamesState(),
        );
        return names;
      }

      for (final locale in const [Locale('en'), Locale('fr')]) {
        for (final reason in NamesFailureReason.values) {
          testWidgets('says why: ${reason.name}, $locale', (tester) async {
            await pump(tester, names: failing(reason), locale: locale);
            await tester.pump();

            expect(
              find.text(tester.l10n.namesFailed(reason.name)),
              findsOneWidget,
            );
          });
        }
      }

      testWidgets('says it once', (tester) async {
        await pump(tester, names: failing(NamesFailureReason.badName));
        await tester.pump();
        final text = find.text(tester.l10n.namesFailed('badName'));
        expect(text, findsOneWidget);

        // Past its entrance, its four seconds and its exit: no second one.
        for (var second = 0; second < 8; second++) {
          await tester.pump(const Duration(seconds: 1));
        }

        expect(text, findsNothing);
      });
    });

    testWidgets('M7.12 Switch battle goes back to the list of battles', (
      tester,
    ) async {
      final entry = MockBattleEntryCubit();
      when(entry.choose).thenAnswer((_) async {});
      await pump(tester, entry: entry);

      await tester.tap(find.byTooltip(tester.l10n.battleEntrySwitch));

      verify(entry.choose).called(1);
    });

    testWidgets('M7.12 the log-out is in French too', (tester) async {
      await pump(tester, locale: const Locale('fr'));

      expect(find.byTooltip('Changer de bataille'), findsOneWidget);
      expect(find.byTooltip('Se déconnecter'), findsOneWidget);
      expect(find.byTooltip('Crédits'), findsOneWidget);
    });

    testWidgets('the toolbar masks and shows each overlay on its own', (
      tester,
    ) async {
      await pump(tester);
      expect(find.textContaining('Drag to pan'), findsOneWidget);
      expect(find.textContaining('In battle'), findsOneWidget);

      await tester.tap(find.byTooltip('Hide the status'));
      await tester.pump();
      expect(find.textContaining('In battle'), findsNothing);
      expect(find.textContaining('Drag to pan'), findsNothing);
      expect(find.text(tester.l10n.shopUnits), findsOneWidget);
      expect(find.byTooltip(tester.l10n.battleCredits), findsOneWidget);

      await tester.tap(find.byTooltip('Hide the units'));
      await tester.pump();
      expect(find.text(tester.l10n.shopUnits), findsNothing);

      await tester.tap(find.byTooltip('Show the status'));
      await tester.pump();
      expect(find.textContaining('Drag to pan'), findsOneWidget);
      expect(find.text(tester.l10n.shopUnits), findsNothing);
    });

    testWidgets('the toolbar holds the battle log, in sight whatever lies '
        'over the map', (tester) async {
      await pump(tester);
      expect(find.byTooltip(tester.l10n.battleLogOpen), findsNothing);

      await show(tester, _playing.copyWith(battleId: () => 'b-1'));
      snapshots.add(
        const BattleSnapshot(
          units: {},
          relics: [RelicView(relicId: 'relic-1', position: Position(0, 0, 0))],
          section: SectionPrivate(money: 0, xp: 0),
          team: 'blue',
          sectionId: 's-blue',
        ),
      );
      await tester.runAsync(pumpEventQueue);
      await tester.pump();
      final log = tester.getRect(find.byTooltip(tester.l10n.battleLogOpen));
      final strip = tester.getRect(find.byType(StatusStrip));
      expect(strip.isEmpty, isFalse);
      expect(log.overlaps(strip), isFalse);

      await tester.tap(find.byTooltip('Hide the status'));
      await tester.pump();
      expect(find.byTooltip(tester.l10n.battleLogOpen), findsOneWidget);
    });

    testWidgets('the toolbar is on the right of a wide screen, and the '
        'overlays stay clear of it', (tester) async {
      await pump(tester);
      final size = tester.getSize(find.byType(BattleView));
      final credits = tester.getRect(find.byTooltip(tester.l10n.battleCredits));
      final header = tester.getRect(find.textContaining('Drag to pan'));
      expect(credits.left, greaterThan(size.width - 80));
      expect(header.right, lessThanOrEqualTo(size.width - 56));
      // The phone's buttons are not there.
      expect(find.byTooltip(tester.l10n.battleActionsOpen), findsNothing);
    });

    group('with the overview angle the player chose', () {
      TopDownCamera above() => world.cameras.first as TopDownCamera;

      testWidgets('starts at that angle', (tester) async {
        await settings.setTopDownAngle(70);
        await pump(tester);

        expect(above().pitch, closeTo(70 * degrees2Radians, 1e-9));
      });

      testWidgets('follows a change made while it is open', (tester) async {
        await pump(tester);
        expect(above().pitch, closeTo(55 * degrees2Radians, 1e-9));

        await settings.setTopDownAngle(30);
        await tester.pump();

        expect(above().pitch, closeTo(30 * degrees2Radians, 1e-9));
      });
    });

    group('with the keys the player chose', () {
      TopDownCamera above() => world.cameras.first as TopDownCamera;

      testWidgets('turns the overview with them, and no longer with the '
          'default ones', (tester) async {
        await settings.rebind(BattleCommand.turnLeft, LogicalKeyboardKey.keyA);
        await settings.rebind(BattleCommand.zoomIn, LogicalKeyboardKey.keyZ);
        await pump(tester);
        final heading = above().heading;
        final distance = above().distance;

        await tester.sendKeyEvent(LogicalKeyboardKey.keyQ);
        expect(above().heading, heading);

        await tester.sendKeyEvent(LogicalKeyboardKey.keyA);
        expect(above().heading, isNot(heading));

        await tester.sendKeyEvent(LogicalKeyboardKey.keyZ);
        expect(above().distance, lessThan(distance));
      });

      testWidgets('shows them in the help', (tester) async {
        await settings.rebind(BattleCommand.turnLeft, LogicalKeyboardKey.keyA);
        await pump(tester);

        expect(
          find.textContaining('A/E or two fingers to turn'),
          findsOneWidget,
        );
      });

      testWidgets('opens the settings, and the keys work again after', (
        tester,
      ) async {
        await pump(tester);
        final heading = above().heading;

        await tester.tap(find.byTooltip(tester.l10n.settingsOpen));
        await tester.pumpAndSettle();
        expect(find.byType(SettingsPage), findsOneWidget);

        await tester.tap(find.byType(BackButton));
        await tester.pumpAndSettle();
        expect(find.byType(SettingsPage), findsNothing);

        await tester.sendKeyEvent(LogicalKeyboardKey.keyE);
        expect(above().heading, isNot(heading));
      });
    });

    group('the texts of its panels', () {
      TopDownCamera above() => world.cameras.first as TopDownCamera;

      Finder status(WidgetTester tester) =>
          find.textContaining(tester.l10n.battleStatus('playing'));

      Future<void> selectStatus(WidgetTester tester) =>
          tester.dragSelect(status(tester), status(tester));

      testWidgets('the status can be copied', (tester) async {
        await pump(tester);

        await tester.expectCopyable(status(tester));
      });

      testWidgets('the help can be copied', (tester) async {
        await pump(tester);

        await tester.expectCopyable(find.textContaining('Drag to pan'));
      });

      testWidgets("the map's credits can be copied", (tester) async {
        await pump(tester);
        await tester.tap(find.byTooltip(tester.l10n.battleCredits));
        await tester.pumpAndSettle();

        await tester.expectCopyable(
          find.textContaining(map.spec.attribution.first),
        );
      });

      testWidgets('the keys move the camera while one is selected', (
        tester,
      ) async {
        await pump(tester);
        await selectStatus(tester);
        final heading = above().heading;

        await tester.sendKeyEvent(LogicalKeyboardKey.keyE);

        expect(above().heading, isNot(equals(heading)));
      });

      testWidgets('a press on the map ends the selection', (tester) async {
        final copied = captureClipboard(tester);
        await pump(tester);
        await selectStatus(tester);

        await tester.tapAt(tester.getCenter(find.byType(BattleView)));
        await tester.pumpAndSettle();
        await tester.sendShortcut(LogicalKeyboardKey.keyC);

        expect(copied(), isNull);
      });

      testWidgets('the keys move the camera after the selection ended', (
        tester,
      ) async {
        await pump(tester);
        await selectStatus(tester);
        await tester.tapAt(tester.getCenter(find.byType(BattleView)));
        await tester.pumpAndSettle();
        final heading = above().heading;

        await tester.sendKeyEvent(LogicalKeyboardKey.keyE);

        expect(above().heading, isNot(equals(heading)));
      });

      testWidgets('Escape ends the selection', (tester) async {
        final copied = captureClipboard(tester);
        await pump(tester);
        await selectStatus(tester);

        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await tester.pumpAndSettle();
        await tester.sendShortcut(LogicalKeyboardKey.keyC);

        expect(copied(), isNull);
      });
    });

    for (final modifier in [
      LogicalKeyboardKey.controlLeft,
      LogicalKeyboardKey.metaLeft,
    ]) {
      group('with ${modifier.keyLabel} held, as for a shortcut', () {
        testWidgets('a key of the view does not move the camera', (
          tester,
        ) async {
          await pump(tester);
          final camera = world.cameras.first as TopDownCamera;
          final heading = camera.heading;

          await tester.sendShortcut(
            LogicalKeyboardKey.keyE,
            modifiers: [modifier],
          );

          expect(camera.heading, equals(heading));
        });

        testWidgets('Enter does not confirm the previewed move', (
          tester,
        ) async {
          when(() => cubit.state).thenReturn(
            _playing.copyWith(
              selectedId: () => 'c-1',
              pendingMove: () => const PendingMove(
                unitId: 'c-1',
                from: Position(0, 0, 0),
                plan: MoveRefused(PreCheckRefusal.noPath),
              ),
            ),
          );
          await pump(tester);

          await tester.sendShortcut(
            LogicalKeyboardKey.enter,
            modifiers: [modifier],
          );

          verifyNever(() => cubit.add(const BattleConfirmed()));
        });
      });
    }

    group('on a phone', () {
      // A tall screen with a status bar and a gesture bar.
      Future<void> pumpPhone(
        WidgetTester tester, {
        Locale? locale,
        AuthenticationBloc? authentication,
        BattleEntryCubit? entry,
        BattleLogRepository? logs,
      }) async {
        tester.view.physicalSize = const Size(400, 800);
        tester.view.devicePixelRatio = 1;
        tester.view.padding = const FakeViewPadding(top: 24, bottom: 40);
        addTearDown(tester.view.reset);
        await pump(
          tester,
          locale: locale,
          authentication: authentication,
          entry: entry,
          logs: logs,
        );
      }

      testWidgets('shows the map, the active unit display at the top left, '
          'the settings button at the top right and the action button at '
          'the bottom right, and nothing else', (tester) async {
        when(() => cubit.state).thenReturn(_fromAbove);
        cubit.slots = _slots;
        await pumpPhone(tester);

        final display = tester.getRect(find.text('saint_lo_1km - blue'));
        final settings = tester.getRect(
          find.byTooltip(tester.l10n.settingsOpen),
        );
        final actions = tester.getRect(
          find.byTooltip(tester.l10n.battleActionsOpen),
        );
        // Under the status bar, over the gesture bar, 12 px from the edge.
        expect(display.top, greaterThanOrEqualTo(24));
        expect(display.left, lessThan(60));
        expect(settings.size, const Size.square(56));
        expect(settings.right, 400 - 12);
        expect(settings.top, greaterThanOrEqualTo(24));
        expect(actions.size, const Size.square(56));
        expect(actions.right, 400 - 12);
        expect(actions.bottom, lessThanOrEqualTo(800 - 40));
        // None of the wide screen's overlays.
        expect(find.byTooltip(tester.l10n.battleCredits), findsNothing);
        expect(find.byTooltip('Unit view'), findsNothing);
        expect(find.text(tester.l10n.shopUnits), findsNothing);
        expect(find.textContaining('In battle'), findsNothing);
        expect(find.textContaining('Drag to pan'), findsNothing);
      });

      testWidgets('held sideways, keeps its buttons in the corners, and its '
          'sheets no wider than 420, clear of the active unit display', (
        tester,
      ) async {
        // A Pixel 6 turned sideways: wider than 600, but not a tablet.
        tester.view.physicalSize = const Size(915, 412);
        tester.view.devicePixelRatio = 1;
        tester.view.padding = const FakeViewPadding(top: 24, left: 32);
        addTearDown(tester.view.reset);
        when(() => cubit.state).thenReturn(_fromAbove);
        cubit.slots = _slots;
        await pump(tester);

        final settings = tester.getRect(
          find.byTooltip(tester.l10n.settingsOpen),
        );
        final actions = tester.getRect(
          find.byTooltip(tester.l10n.battleActionsOpen),
        );
        expect(settings.right, 915 - 12);
        expect(actions.right, 915 - 12);
        expect(actions.bottom, 412 - 12);
        expect(find.byTooltip(tester.l10n.battleCredits), findsNothing);
        expect(find.byTooltip('Unit view'), findsNothing);

        await tester.tap(find.byTooltip(tester.l10n.battleActionsOpen));
        await tester.pump();
        final display = tester.getRect(find.byType(ActiveUnitDisplay));
        final bar = tester.getRect(find.byType(UnitActionBar));
        expect(bar.left, greaterThanOrEqualTo(915 - 12 - 420));
        expect(bar.left, greaterThan(display.right));
        await tester.tap(find.byTooltip(tester.l10n.battleActionsClose));
        await tester.pump();

        await tester.tap(find.byTooltip(tester.l10n.settingsOpen));
        await tester.pump();
        // The menu stops above the action button.
        expect(
          tester.getRect(find.byType(PhoneMenu)).bottom,
          lessThanOrEqualTo(actions.top),
        );
        await tester.tap(find.text(tester.l10n.battleMenuUnits));
        await tester.pump();

        final sheet = tester.getRect(find.byType(SidePanel));
        expect(sheet.right, lessThanOrEqualTo(915 - 12));
        expect(sheet.width, lessThanOrEqualTo(420));
        expect(sheet.left, greaterThan(display.right));
        expect(sheet.bottom, lessThanOrEqualTo(actions.top));
      });

      testWidgets('a tablet held upright has the toolbar along the right', (
        tester,
      ) async {
        tester.view.physicalSize = const Size(800, 1280);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await pump(tester);

        expect(find.byTooltip(tester.l10n.battleCredits), findsOneWidget);
        expect(find.byTooltip(tester.l10n.battleActionsOpen), findsNothing);
      });

      testWidgets('the active unit display shows the selected unit', (
        tester,
      ) async {
        when(() => cubit.state).thenReturn(_fromAbove);
        await pumpPhone(tester);

        expect(
          find.descendant(
            of: find.byType(ActiveUnitDisplay),
            matching: find.text(
              tester.l10n.unitNamed(
                drawnUnitName('c-1'),
                tester.l10n.unitTypeName('commander'),
              ),
            ),
          ),
          findsOneWidget,
        );
        expect(find.text('HP 200 / 200'), findsOneWidget);
        expect(find.text('Position 1000 m, 1000 m'), findsOneWidget);
        expect(find.text('Morale 100 / 100'), findsOneWidget);
      });

      testWidgets('the action button opens the actions above it; choosing '
          'one closes them and aims it', (tester) async {
        when(() => cubit.state).thenReturn(_fromAbove);
        cubit.slots = _slots;
        await pumpPhone(tester);
        expect(find.byTooltip('Unit view'), findsNothing);

        await tester.tap(find.byTooltip(tester.l10n.battleActionsOpen));
        await tester.pump();
        final view = tester.getRect(find.byTooltip('Unit view'));
        expect(
          view.bottom,
          lessThan(
            tester.getRect(find.byTooltip(tester.l10n.battleActionsClose)).top,
          ),
        );
        expect(find.text(tester.l10n.battlePhoneHint), findsOneWidget);

        await tester.tap(find.byTooltip('Move'));
        await tester.pump();
        verify(() => cubit.add(const BattleActionChosen(UnitAction.move)))
            .called(1);
        expect(find.byTooltip('Unit view'), findsNothing);
        expect(find.byTooltip(tester.l10n.battleActionsOpen), findsOneWidget);
      });

      testWidgets('the actions say to select a unit while none is', (
        tester,
      ) async {
        when(() => cubit.state).thenReturn(_playing);
        await pumpPhone(tester);

        await tester.tap(find.byTooltip(tester.l10n.battleActionsOpen));
        await tester.pump();
        expect(find.text(tester.l10n.battleActionsNoUnit), findsOneWidget);

        await tester.tap(find.byTooltip(tester.l10n.battleActionsClose));
        await tester.pump();
        expect(find.text(tester.l10n.battleActionsNoUnit), findsNothing);
      });

      testWidgets('a tap on the map closes what a button opened, and gives '
          'no order', (tester) async {
        when(() => cubit.state).thenReturn(_fromAbove);
        cubit.slots = _slots;
        await pumpPhone(tester);
        await tester.tap(find.byTooltip(tester.l10n.battleActionsOpen));
        await tester.pump();

        await tester.tapAt(const Offset(200, 400));
        await tester.pump();

        expect(find.byTooltip('Unit view'), findsNothing);
        verifyNever(() => cubit.add(any(that: isA<BattleUnitSelected>())));
      });

      testWidgets('the settings button opens the menu; each entry opens '
          'its own, and the menu closes', (tester) async {
        when(() => cubit.state).thenReturn(_fromAbove);
        await pumpPhone(tester);

        await tester.tap(find.byTooltip(tester.l10n.settingsOpen));
        await tester.pump();
        expect(find.text(tester.l10n.battleMenuUnits), findsOneWidget);
        expect(find.text(tester.l10n.battleCredits), findsOneWidget);
        expect(find.text(tester.l10n.battleEntrySwitch), findsOneWidget);
        expect(find.text(tester.l10n.authenticationLogOut), findsOneWidget);

        await tester.tap(find.text(tester.l10n.settingsOpen).last);
        await tester.pumpAndSettle();
        expect(find.byType(SettingsPage), findsOneWidget);
        await tester.tap(find.byType(BackButton));
        await tester.pumpAndSettle();
        expect(find.text(tester.l10n.battleCredits), findsNothing);
      });

      testWidgets('the menu holds the help, in a dialog', (tester) async {
        when(() => cubit.state).thenReturn(_fromAbove);
        await pumpPhone(tester);
        await tester.tap(find.byTooltip(tester.l10n.settingsOpen));
        await tester.pump();

        await tester.tap(find.text(tester.l10n.battleHelpShow));
        await tester.pumpAndSettle();
        expect(find.textContaining('Drag to pan'), findsOneWidget);

        await tester.tap(find.text(tester.l10n.battleCreditsClose));
        await tester.pumpAndSettle();
        expect(find.textContaining('Drag to pan'), findsNothing);
      });

      testWidgets('the menu holds the credits', (tester) async {
        when(() => cubit.state).thenReturn(_fromAbove);
        await pumpPhone(tester);
        await tester.tap(find.byTooltip(tester.l10n.settingsOpen));
        await tester.pump();

        await tester.tap(find.text(tester.l10n.battleCredits));
        await tester.pumpAndSettle();
        expect(find.textContaining(map.spec.attribution.first), findsOneWidget);
      });

      testWidgets('the menu says why the battle stopped', (tester) async {
        when(() => cubit.state).thenReturn(
          _fromAbove.copyWith(
            status: BattleStatus.stopped,
            stopReason: StopReason.battleEnded,
          ),
        );
        await pumpPhone(tester);

        await tester.tap(find.byTooltip(tester.l10n.settingsOpen));
        await tester.pump();

        expect(
          find.textContaining(tester.l10n.battleStopReason('battleEnded')),
          findsOneWidget,
        );
      });

      testWidgets("the menu's status can be copied", (tester) async {
        when(() => cubit.state).thenReturn(_fromAbove);
        await pumpPhone(tester);
        await tester.tap(find.byTooltip(tester.l10n.settingsOpen));
        await tester.pump();

        await tester.expectCopyable(
          find.text(tester.l10n.battleStatus('playing')),
        );
      });

      testWidgets('the help of the menu can be copied', (tester) async {
        when(() => cubit.state).thenReturn(_fromAbove);
        await pumpPhone(tester);
        await tester.tap(find.byTooltip(tester.l10n.settingsOpen));
        await tester.pump();
        await tester.tap(find.text(tester.l10n.battleHelpShow));
        await tester.pumpAndSettle();

        await tester.expectCopyable(find.textContaining('Drag to pan'));
      });

      testWidgets('the menu switches battle and logs out', (tester) async {
        final authentication = MockAuthenticationBloc();
        whenListen(
          authentication,
          const Stream<AuthenticationState>.empty(),
          initialState: const AuthenticationState(
            status: AuthenticationStatus.authenticated,
            accountId: 'a-1',
          ),
        );
        final entry = MockBattleEntryCubit();
        whenListen(
          entry,
          const Stream<BattleEntryState>.empty(),
          initialState: const BattleEntryLocating(),
        );
        when(entry.choose).thenAnswer((_) async {});
        when(() => cubit.state).thenReturn(_fromAbove);
        await pumpPhone(tester, authentication: authentication, entry: entry);

        await tester.tap(find.byTooltip(tester.l10n.settingsOpen));
        await tester.pump();
        await tester.tap(find.text(tester.l10n.battleEntrySwitch));
        await tester.pump();
        verify(entry.choose).called(1);

        await tester.tap(find.byTooltip(tester.l10n.settingsOpen));
        await tester.pump();
        await tester.tap(find.text(tester.l10n.authenticationLogOut));
        await tester.pump();
        verify(() => authentication.add(const AuthenticationLogOutRequested()))
            .called(1);
      });

      testWidgets('the menu opens the units, the storage and the shop under '
          'their tabs, and the buttons stay', (tester) async {
        when(() => cubit.state).thenReturn(_fromAbove);
        cubit.slots = _slots;
        await pumpPhone(tester);
        snapshots.add(
          const BattleSnapshot(
            units: {
              'c-1': blueCommander,
              's-1': storedSoldier,
              'hq-blue': blueHq,
            },
            relics: [
              RelicView(relicId: 'relic-1', position: Position(0, 0, 0)),
            ],
            section: SectionPrivate(money: 0, xp: 0),
            team: 'blue',
            sectionId: 's-blue',
          ),
        );
        await tester.runAsync(pumpEventQueue);
        await tester.pump();

        await tester.tap(find.byTooltip(tester.l10n.settingsOpen));
        await tester.pump();
        await tester.tap(find.text(tester.l10n.battleMenuUnits));
        await tester.pump();
        expect(find.widgetWithText(Tab, 'Units (1/5)'), findsOneWidget);
        expect(find.byTooltip(tester.l10n.settingsOpen), findsOneWidget);
        expect(find.byTooltip(tester.l10n.battleActionsOpen), findsOneWidget);

        await tester.tap(find.text('Storage (1/10)'));
        await tester.pump();
        final deploy = tester.getRect(find.text(tester.l10n.storageDeploy));
        expect(deploy.bottom, lessThan(800 * 0.7));

        await tester.tap(find.text(tester.l10n.shopOpen));
        await tester.pump();
        expect(find.text(tester.l10n.storageDeploy), findsNothing);
        expect(find.text(tester.l10n.shopWaiting), findsOneWidget);
      });

      testWidgets('the menu opens the battle log', (tester) async {
        final logs = MockBattleLogRepository();
        when(() => cubit.state)
            .thenReturn(_fromAbove.copyWith(battleId: () => 'b-1'));
        await pumpPhone(tester, logs: logs);
        await tester.tap(find.byTooltip(tester.l10n.settingsOpen));
        await tester.pump();

        expect(find.text(tester.l10n.battleLogOpen), findsOneWidget);
      });

      testWidgets("from a unit's eyes the actions fire along the reticle", (
        tester,
      ) async {
        when(() => cubit.state).thenReturn(_fromAbove);
        cubit.slots = _slots;
        await pumpPhone(tester);
        await show(tester, _fromCommander);

        await tester.tap(find.byTooltip(tester.l10n.battleActionsOpen));
        await tester.pump();
        await tester.tap(find.byTooltip('Fire'));
        await tester.pump();

        verify(() => cubit.add(any(that: isA<BattleFiredAimed>()))).called(1);
      });

      testWidgets('the menu opens the log of an ended battle', (tester) async {
        final logs = MockBattleLogRepository();
        when(() => logs.read('b-1'))
            .thenAnswer((_) async => (sectionId: 's-1', lines: <LogLine>[]));
        when(
          () => cubit.state,
        ).thenReturn(_fromAbove.copyWith(ended: true, battleId: () => 'b-1'));
        await pumpPhone(tester, logs: logs);
        await tester.tap(find.byTooltip(tester.l10n.settingsOpen));
        await tester.pump();
        await tester.tap(find.text(tester.l10n.battleLogOpen));
        for (var i = 0; i < 5; i++) {
          await tester.pump(const Duration(milliseconds: 200));
        }

        expect(find.byType(BattleLogPage), findsOneWidget);
      });

      testWidgets('shows the arrival note of the selected unit only', (
        tester,
      ) async {
        const note = ArrivalNote(
          unitId: 's-2',
          expected: Duration(minutes: 1),
          host: Duration(minutes: 2),
        );
        when(() => cubit.state)
            .thenReturn(_fromAbove.copyWith(arrivalNote: () => note));
        await pumpPhone(tester);
        Finder texts() => find.descendant(
          of: find.byType(PhoneOrderStatus),
          matching: find.byType(Text),
        );
        expect(texts(), findsNothing);

        when(() => cubit.state).thenReturn(
          _fromAbove.copyWith(
            arrivalNote: () => const ArrivalNote(
              unitId: 'c-1',
              expected: Duration(minutes: 1),
              host: Duration(minutes: 2),
            ),
          ),
        );
        await show(tester, cubit.state);
        expect(texts(), findsWidgets);
      });

      testWidgets('is in French too', (tester) async {
        when(() => cubit.state).thenReturn(_fromAbove);
        await pumpPhone(tester, locale: const Locale('fr'));

        expect(find.byTooltip(tester.l10n.battleActionsOpen), findsOneWidget);
        expect(find.byTooltip('Paramètres'), findsOneWidget);
        expect(find.text('Moral 100 / 100'), findsOneWidget);
        await tester.tap(find.byTooltip('Paramètres'));
        await tester.pump();
        expect(find.text('Unités, stockage et boutique'), findsOneWidget);
        await tester.tap(find.text('Aide'));
        await tester.pumpAndSettle();
        expect(find.textContaining('Glisser pour déplacer'), findsOneWidget);
      });
    });

    testWidgets(
      'decision 236 hands the world the battle time of the view, which '
      'glides the units to their destination by',
      (tester) async {
        when(() => cubit.state)
            .thenReturn(_playing.copyWith(viewAt: const Duration(hours: 1)));
        await pump(tester);

        expect(world.battleTime, const Duration(hours: 1));
      },
    );

    testWidgets('names only the selected unit, close up too, and moves on '
        'each frame', (tester) async {
      await pump(tester);
      tick(0.5);
      await tester.pump();

      expect(world.seconds, 0.5);
      expect(find.byKey(const ValueKey('unit-label-c-1')), findsNothing);
      expect(find.byKey(const ValueKey('unit-label-r-1')), findsNothing);

      await show(tester, _playing.copyWith(selectedId: () => 'c-1'));
      expect(
        tester.widget<Text>(find.byKey(const ValueKey('unit-label-c-1'))).data,
        equals(unitLabel(tester.l10n, const BattleNames(), blueCommander)),
      );
      expect(find.byKey(const ValueKey('unit-label-r-1')), findsNothing);
    });

    testWidgets('M7.1 a tap on a unit of its section names it to the bloc, '
        'which selects it or lets it go', (tester) async {
      await pump(tester);

      await tester.tapAt(onScreen(tester, 'c-1'));
      expect(lastTap().pick.unitId, equals('c-1'));

      when(() => cubit.state)
          .thenReturn(_playing.copyWith(selectedId: () => 'c-1'));
      await tester.tapAt(onScreen(tester, 'c-1'));
      expect(lastTap().pick.unitId, equals('c-1'));
    });

    testWidgets('M7.17 a tap on the ground sends no order and prepares none: '
        'no action is chosen', (tester) async {
      when(() => cubit.state)
          .thenReturn(_playing.copyWith(selectedId: () => 'c-1'));
      await pump(tester);

      await tester.tapAt(const Offset(600, 500));

      verifyNever(
        () => cubit.add(any(that: isA<BattleMovePreviewRequested>())),
      );
      verifyNever(() => cubit.add(any(that: isA<BattleMoveOrdered>())));
      verifyNever(() => cubit.add(any(that: isA<BattleAimed>())));
      verifyNever(() => cubit.add(any(that: isA<BattleUnitSelected>())));
    });

    testWidgets('M7.17 with Move chosen a tap on the ground aims it there; '
        'nothing is sent by it', (tester) async {
      when(() => cubit.state).thenReturn(
        _playing.copyWith(
          selectedId: () => 'c-1',
          aiming: () => UnitAction.move,
        ),
      );
      await pump(tester);

      await tester.tapAt(const Offset(600, 500));
      final tap = lastTap();
      expect(tap.pick.place!.y, greaterThan(blueCommander.position!.y));
      expect(tap.pick.unitId, isNull);
      expect(tap.firstPerson, isFalse);

      verifyNever(() => cubit.add(any(that: isA<BattleMoveOrdered>())));
      verifyNever(() => cubit.add(any(that: isA<BattleUnitSelected>())));
    });

    testWidgets('M7.17 with an action that needs a unit, a tap on the ground '
        'is no aim, and a tap on an enemy is', (tester) async {
      when(() => cubit.state).thenReturn(
        _playing.copyWith(
          units: {'c-1': blueCommander, 'r-1': _enemyNearby},
          selectedId: () => 'c-1',
          aiming: () => UnitAction.fire,
        ),
      );
      await pump(tester);

      await tester.tapAt(const Offset(600, 500));
      expect(lastTap().pick.enemyId, isNull);

      await tester.tapAt(onScreen(tester, 'r-1'));
      expect(lastTap().pick.enemyId, equals('r-1'));
    });

    testWidgets('M7.17 with Fire chosen a tap on a unit of the section selects '
        'it, and with Heal chosen aims at it', (tester) async {
      when(() => cubit.state).thenReturn(
        _playing.copyWith(
          selectedId: () => 'c-1',
          aiming: () => UnitAction.fire,
        ),
      );
      await pump(tester);
      await tester.tapAt(onScreen(tester, 'c-1'));
      // A friend is no enemy: a shot does not aim at it (decision 247).
      final friend = lastTap().pick;
      expect(friend.unitId, equals('c-1'));
      expect(friend.enemyId, isNull);

      when(() => cubit.state).thenReturn(
        _playing.copyWith(
          selectedId: () => 'c-1',
          aiming: () => UnitAction.heal,
        ),
      );
      await tester.tapAt(onScreen(tester, 'c-1'));
      expect(lastTap().pick.unitId, equals('c-1'));
    });

    testWidgets('the centre button of a unit selects it, and centres the '
        'view on it', (tester) async {
      await pump(tester);

      await tester.tap(find.byTooltip('Centre on commander'));

      verify(() => cubit.add(const BattleUnitSelected('c-1'))).called(1);
    });

    group('the HQ, a unit (decision 265)', () {
      /// The HQ of [team] at [at]; its own state when [told] (decision 264).
      UnitView hqAt(Position at, {String team = 'blue', bool told = true}) =>
          UnitView(
            sectionId: null,
            unitId: 'hq-$team',
            unitType: 'hq',
            team: team,
            position: at,
            hp: 900,
            maxHp: 1000,
            private: told
                ? const UnitPrivate(
                    sightRangeM: 30,
                    place: UnitPlace.deployed,
                    ap: ApView(
                      value: 30,
                      at: Duration.zero,
                      perHour: 1,
                      max: 30,
                    ),
                    morale: 100,
                    rounds: 0,
                    xpEarned: 0,
                    xpUnspent: 0,
                  )
                : null,
          );
      final hq = hqAt(const Position(50500, 5500, 3000));
      final withHq = _playing.copyWith(
        units: {..._playing.units, 'hq-blue': hq},
      );

      testWidgets('HQ-14 is in the units tab with its HP and AP, and a '
          'button that centres the view on it', (tester) async {
        when(() => cubit.state).thenReturn(withHq);
        await pump(tester);

        expect(find.text('HQ · HP 900/1000 · AP 30.0'), findsOneWidget);
        await tester.tap(find.byTooltip(tester.l10n.unitsCentreOnHq));
        await tester.pump();

        // Centring on the HQ selects it, as a unit's button does.
        verify(() => cubit.add(const BattleUnitSelected('hq-blue'))).called(1);
      });

      testWidgets('HQ-10 shows the AP of an HQ it has none of as a dash', (
        tester,
      ) async {
        when(() => cubit.state).thenReturn(
          _playing.copyWith(
            units: {
              ..._playing.units,
              'hq-blue': hqAt(const Position(50500, 5500, 3000), told: false),
            },
          ),
        );
        await pump(tester);

        expect(find.text('HQ · HP 900/1000 · AP –'), findsOneWidget);
      });

      group('HQ-09 decision 263 selected like a unit', () {
        const ally = UnitView(
          unitId: 'a-1',
          unitType: 'soldier',
          sectionId: 's-ally',
          team: 'blue',
          hp: 100,
          maxHp: 100,
          position: Position(50500, 6000, 3000),
        );
        final selected = withHq.copyWith(selectedId: () => 'hq-blue');
        final managed = selected.copyWith(
          managesHq: true,
          actionBar: const [
            ActionSlot(UnitAction.move),
            ActionSlot(UnitAction.heal),
            ActionSlot(UnitAction.transfer),
          ],
        );

        /// Where the HQ [at] shows, with the camera the view starts with.
        Offset hqOnScreen(WidgetTester tester, Position at) {
          final camera = TopDownCamera(
            target: world.drawn['c-1']!,
            distance: 120,
          );
          final base = worldOf(at)
            ..y = world.surface.heightAt(worldOf(at).x, worldOf(at).z);
          return camera
              .view(tester.getSize(find.byType(BattleView)))
              .project(base + Vector3(0, 5, 0))!;
        }

        testWidgets('a tap on its row selects it', (tester) async {
          when(() => cubit.state).thenReturn(withHq);
          await pump(tester);

          await tester.tap(find.text('HQ · HP 900/1000 · AP 30.0'));

          verify(() => cubit.add(const BattleUnitSelected('hq-blue')))
              .called(1);
        });

        testWidgets('a tap on the own HQ in the world selects it; decision '
            '237 an enemy HQ is not selected', (tester) async {
          const away = Position(50500, 9500, 3000);
          const enemyAt = Position(46500, 5500, 3000);
          when(() => cubit.state).thenReturn(
            _playing.copyWith(
              units: {
                ..._playing.units,
                'hq-blue': hqAt(away),
                'hq-red': hqAt(enemyAt, team: 'red', told: false),
              },
            ),
          );
          await pump(tester);

          await tester.tapAt(hqOnScreen(tester, away));
          expect(lastTap().pick.unitId, equals('hq-blue'));

          await tester.tapAt(hqOnScreen(tester, enemyAt));
          expect(lastTap().pick.unitId, equals('hq-red'));
        });

        testWidgets('its manager sees its card and its bar; the bar chooses '
            'the action', (tester) async {
          when(() => cubit.state).thenReturn(managed);
          await pump(tester);

          expect(find.text(tester.l10n.hqCardYouManage), findsOneWidget);
          expect(find.text('HP 900 / 1000'), findsOneWidget);
          expect(
            find.byTooltip(tester.l10n.battleActionName('transfer')),
            findsOneWidget,
          );

          await tester.tap(
            find.byTooltip(tester.l10n.battleActionName('move')),
          );
          verify(() => cubit.add(const BattleActionChosen(UnitAction.move)))
              .called(1);
        });

        testWidgets('another player of the team sees its card and no bar', (
          tester,
        ) async {
          when(() => cubit.state).thenReturn(selected);
          await pump(tester);

          expect(find.text(tester.l10n.hqCardOtherManages), findsOneWidget);
          expect(
            find.byTooltip(tester.l10n.battleActionName('move')),
            findsNothing,
          );
        });

        testWidgets('HQ-50 aiming Heal, a tap on a unit aims at it', (
          tester,
        ) async {
          when(() => cubit.state)
              .thenReturn(managed.copyWith(aiming: () => UnitAction.heal));
          await pump(tester);

          await tester.tapAt(onScreen(tester, 'c-1'));

          expect(lastTap().pick.unitId, equals('c-1'));
          verifyNever(() => cubit.add(any(that: isA<BattleUnitSelected>())));
        });

        testWidgets('HQ-10 aiming Move, a tap on the ground aims at the '
            'place', (tester) async {
          when(() => cubit.state)
              .thenReturn(managed.copyWith(aiming: () => UnitAction.move));
          await pump(tester);

          await tester.tapAt(const Offset(300, 200));

          expect(lastTap().pick.place, isNotNull);
          verifyNever(
            () => cubit.add(any(that: isA<BattleMovePreviewRequested>())),
          );
        });

        testWidgets('HQ-51 Hand over hands the HQ to the section the manager '
            'picks, shown by its name', (tester) async {
          when(
            () => cubit.state,
          ).thenReturn(managed.copyWith(units: {...withHq.units, 'a-1': ally}));
          when(() => cubit.isClosed).thenReturn(false);
          await pump(tester);

          await tester.tap(
            find.byTooltip(tester.l10n.battleActionName('transfer')),
          );
          await tester.pumpAndSettle();
          await tester.tap(find.text(drawnSectionName('s-ally')));
          await tester.pumpAndSettle();

          verify(() => cubit.add(const BattleHqTransferred('s-ally')))
              .called(1);
          verifyNever(() => cubit.add(any(that: isA<BattleActionChosen>())));
        });

        testWidgets('HQ-51 closing the dialog hands over nothing', (
          tester,
        ) async {
          when(() => cubit.state).thenReturn(managed);
          await pump(tester);

          await tester.tap(
            find.byTooltip(tester.l10n.battleActionName('transfer')),
          );
          await tester.pumpAndSettle();
          await tester.tapAt(Offset.zero);
          await tester.pumpAndSettle();

          verifyNever(() => cubit.add(any(that: isA<BattleHqTransferred>())));
        });

        testWidgets('HQ-51 a battle that closed while the dialog was open '
            'hands over nothing', (tester) async {
          when(
            () => cubit.state,
          ).thenReturn(managed.copyWith(units: {...withHq.units, 'a-1': ally}));
          when(() => cubit.isClosed).thenReturn(true);
          await pump(tester);

          await tester.tap(
            find.byTooltip(tester.l10n.battleActionName('transfer')),
          );
          await tester.pumpAndSettle();
          await tester.tap(find.text(drawnSectionName('s-ally')));
          await tester.pumpAndSettle();

          verifyNever(() => cubit.add(any(that: isA<BattleHqTransferred>())));
        });
      });
    });

    testWidgets('UNIT-39 UNIT-40 the tabs say how many units are on the '
        'field and in storage, and how many there can be', (tester) async {
      await pump(tester);
      expect(find.widgetWithText(Tab, tester.l10n.shopUnits), findsOneWidget);
      expect(find.widgetWithText(Tab, tester.l10n.storageTab), findsOneWidget);

      snapshots.add(
        const BattleSnapshot(
          units: {'c-1': blueCommander, 's-1': storedSoldier},
          relics: [],
          section: SectionPrivate(money: 0, xp: 0),
          team: 'blue',
          sectionId: 's-blue',
        ),
      );
      await tester.runAsync(pumpEventQueue);
      await tester.pump();

      expect(find.widgetWithText(Tab, 'Units (1/5)'), findsOneWidget);
      expect(find.widgetWithText(Tab, 'Storage (1/10)'), findsOneWidget);
    });

    testWidgets('M7.8 a previewed move is drawn as a line, shows its cost, '
        'and confirms or cancels', (tester) async {
      const points = [Position(50500, 5500, 3000), Position(52500, 5500, 3000)];
      final pending = PendingMove(
        unitId: 'c-1',
        from: blueCommander.position!,
        plan: const MovePreview(
          destination: Position(52500, 5500, 3000),
          cells: [Cell(5, 0), Cell(7, 0)],
          points: points,
          costAp: 20,
          lengthM: 20,
          arrivesAt: Duration(hours: 1, seconds: 4),
        ),
      );
      when(() => cubit.state).thenReturn(
        _playing.copyWith(selectedId: () => 'c-1', pendingMove: () => pending),
      );
      await pump(tester);

      expect(world.path, points);
      expect(find.text('Move: 20 AP of 30 · arrives in 4 s'), findsOneWidget);

      await tester.tap(find.text(tester.l10n.moveConfirm));
      verify(() => cubit.add(const BattleMoveConfirmed())).called(1);
      await tester.tap(find.text(tester.l10n.moveCancel));
      verify(() => cubit.add(const BattleMoveCancelled())).called(1);

      // The preview over, the line goes.
      await show(tester, _playing.copyWith(selectedId: () => 'c-1'));
      expect(world.path, isNull);
      expect(find.text(tester.l10n.moveConfirm), findsNothing);
    });

    testWidgets('M7.8 the preview of another unit is not shown with the '
        'selected one, nor the arrival note of another', (tester) async {
      when(() => cubit.state).thenReturn(
        _playing.copyWith(
          selectedId: () => 'c-1',
          pendingMove: () => const PendingMove(
            unitId: 's-2',
            from: Position(0, 0, 0),
            plan: MoveRefused(PreCheckRefusal.noPath),
          ),
          arrivalNote: () => const ArrivalNote(
            unitId: 's-2',
            expected: Duration.zero,
            host: Duration(minutes: 1),
          ),
        ),
      );
      await pump(tester);

      expect(find.textContaining('Cannot move there'), findsNothing);
      expect(find.textContaining('The host has the unit arrive'), findsNothing);
    });

    testWidgets('M7.8 Escape gives up a previewed move before it clears the '
        'selection', (tester) async {
      when(() => cubit.state).thenReturn(
        _playing.copyWith(
          selectedId: () => 'c-1',
          pendingMove: () => const PendingMove(
            unitId: 'c-1',
            from: Position(0, 0, 0),
            plan: MoveRefused(PreCheckRefusal.noPath),
          ),
        ),
      );
      await pump(tester);

      await tester.sendKeyEvent(LogicalKeyboardKey.escape);

      verify(() => cubit.add(const BattleEscaped())).called(1);
      verifyNever(() => cubit.add(any(that: isA<BattleUnitSelected>())));
    });

    testWidgets('M7.1 does nothing with the ground and no selection', (
      tester,
    ) async {
      await pump(tester);

      await tester.tapAt(const Offset(400, 500));
      // The sky.
      await tester.tapAt(const Offset(400, 2));

      verifyNever(() => cubit.add(any(that: isA<BattleMoveOrdered>())));
      verifyNever(
        () => cubit.add(any(that: isA<BattleMovePreviewRequested>())),
      );
    });

    testWidgets('M7.1 shows the selected unit and the answer to its order', (
      tester,
    ) async {
      when(() => cubit.state).thenReturn(
        _playing.copyWith(
          selectedId: () => 'c-1',
          notice: () => const OrderNotice(order: 'move', unitId: 'c-1'),
        ),
      );
      await pump(tester);

      expect(find.text('Commander'), findsOneWidget);
      expect(find.text('HP 200 / 200'), findsOneWidget);
      expect(find.text('AP 30 / 30'), findsOneWidget);
      expect(find.textContaining('move accepted'), findsOneWidget);
    });

    testWidgets('M7.1 shows a refused order and an AP it does not know', (
      tester,
    ) async {
      cubit.ap = null;
      when(() => cubit.state).thenReturn(
        _playing.copyWith(
          selectedId: () => 'c-1',
          notice: () => const OrderNotice(
            order: 'move',
            unitId: 'c-1',
            refusal: 'not_enough_ap',
          ),
        ),
      );
      await pump(tester);

      expect(find.text('AP – / 30'), findsOneWidget);
      expect(
        find.textContaining('move refused: Not enough AP'),
        findsOneWidget,
      );
    });

    testWidgets("M7.1 lists the section's units on the field, with their HP "
        'and AP, and no stored unit', (tester) async {
      when(() => cubit.state).thenReturn(
        _playing.copyWith(
          units: {
            'c-1': blueCommander,
            's-1': storedSoldier,
            'r-1': redSoldier,
          },
        ),
      );
      await pump(tester);
      await storageSees(tester, cubit.state.units);

      expect(find.text('commander · HP 200/200 · AP 30.0'), findsOneWidget);
      // The stored soldier is in the Storage tab; the enemy is not the
      // section's.
      expect(
        find.textContaining(
          tester.l10n.unitNamed(
            drawnUnitName('s-1'),
            tester.l10n.unitTypeName('soldier'),
          ),
        ),
        findsNothing,
      );
      // Deploying is in the storage tab (M7.6).
      expect(find.text(tester.l10n.storageDeploy), findsNothing);
      // Each unit on the field can be centred on and stored.
      expect(find.byTooltip('Centre on commander'), findsOneWidget);
      expect(find.textContaining('Recall'), findsOneWidget);
    });

    testWidgets('says so when every unit of the section is stored', (
      tester,
    ) async {
      when(() => cubit.state).thenReturn(
        _playing.copyWith(units: {'s-1': storedSoldier, 'r-1': redSoldier}),
      );
      await pump(tester);

      expect(find.text(tester.l10n.unitsEmpty), findsOneWidget);
    });

    testWidgets('M7.6 the Storage tab shows the storage, where a '
        'stored unit deploys', (tester) async {
      await pump(tester);
      snapshots.add(
        const BattleSnapshot(
          units: {
            'c-1': blueCommander,
            's-1': storedSoldier,
            'hq-blue': blueHq,
          },
          relics: [],
          section: SectionPrivate(money: 0, xp: 0),
          team: 'blue',
          sectionId: 's-blue',
        ),
      );
      // The cubit lives in the real zone: let its stream deliver.
      await tester.runAsync(pumpEventQueue);
      await tester.pump();

      expect(find.text('Storage (1/10)'), findsOneWidget);
      expect(find.text(tester.l10n.storageDeploy), findsNothing);

      await tester.tap(find.text('Storage (1/10)'));
      await tester.pump();
      expect(find.text(tester.l10n.storageDeploy), findsOneWidget);
      expect(find.textContaining('Deploying costs 10 AP'), findsOneWidget);

      await tester.tap(find.text(tester.l10n.storageDeploy));
      await openDialog(tester);
      await tester.tap(find.text(tester.l10n.orderPreviewConfirm));
      await tester.pump();
      // The bloc lives in the real zone: let its order run.
      await tester.runAsync(pumpEventQueue);
      await tester.pump();
      expect(find.textContaining('deploy accepted'), findsOneWidget);

      await tester.tap(find.widgetWithText(Tab, 'Units (1/5)'));
      await tester.pump();
      expect(find.text(tester.l10n.storageDeploy), findsNothing);
    });

    testWidgets('a tap on a stored unit of the Storage tab selects it, '
        'though it is not on the map', (tester) async {
      await pump(tester);
      snapshots.add(
        const BattleSnapshot(
          units: {'c-1': blueCommander, 's-1': storedSoldier},
          relics: [],
          section: SectionPrivate(money: 0, xp: 0),
          team: 'blue',
          sectionId: 's-blue',
        ),
      );
      await tester.runAsync(pumpEventQueue);
      await tester.pump();
      await tester.tap(find.text('Storage (1/10)'));
      await tester.pump();
      await tester.tap(
        find.textContaining(
          tester.l10n.unitNamed(
            drawnUnitName('s-1'),
            tester.l10n.unitTypeName('soldier'),
          ),
        ),
      );
      await tester.pump();

      verify(() => cubit.add(const BattleUnitSelected('s-1'))).called(1);
    });

    testWidgets('M7.7 the Shop tab shows what the host lets the section '
        'buy; the tabs take turns', (tester) async {
      await pump(tester);
      snapshots.add(
        const BattleSnapshot(
          units: {
            'c-1': blueCommander,
            's-1': storedSoldier,
            'hq-blue': blueHq,
          },
          relics: [],
          section: SectionPrivate(money: 500, xp: 0),
          roster: shopRoster,
          team: 'blue',
          sectionId: 's-blue',
        ),
      );
      await tester.runAsync(pumpEventQueue);
      await tester.pump();
      expect(find.text(tester.l10n.shopMoney(500)), findsNothing);

      await tester.tap(find.text(tester.l10n.shopOpen));
      await tester.pump();
      expect(find.text(tester.l10n.shopMoney(500)), findsOneWidget);
      expect(find.text('Soldier · 100 w€'), findsOneWidget);
      // No unit selected: the weapons wait for one.
      expect(find.text(tester.l10n.shopPickUnit), findsOneWidget);

      await tester.tap(find.text('Storage (1/10)'));
      await tester.pump();
      expect(find.text(tester.l10n.shopMoney(500)), findsNothing);
      expect(find.text(tester.l10n.storageDeploy), findsOneWidget);

      await tester.tap(find.text(tester.l10n.shopOpen));
      await tester.pump();
      expect(find.text(tester.l10n.storageDeploy), findsNothing);
      await tester.tap(find.text(tester.l10n.shopBuy).first);
      await tester.runAsync(pumpEventQueue);
      await tester.pump();
      expect(find.text('unit purchase accepted'), findsOneWidget);

      await tester.tap(find.widgetWithText(Tab, 'Units (1/5)'));
      await tester.pump();
      expect(find.text(tester.l10n.shopMoney(500)), findsNothing);
    });

    testWidgets('M7.7 with a unit selected the shop lists the weapons it '
        'uses', (tester) async {
      when(() => cubit.state)
          .thenReturn(_playing.copyWith(selectedId: () => 'c-1'));
      await pump(tester);
      snapshots.add(
        const BattleSnapshot(
          units: {'c-1': blueCommander},
          relics: [],
          section: SectionPrivate(money: 500, xp: 0),
          roster: Roster(
            units: [
              RosterUnit(
                unitType: 'commander',
                category: 'commander',
                price: 0,
                weapons: ['rifle'],
              ),
            ],
            weapons: [RosterWeapon(weapon: 'rifle', price: 100)],
          ),
          team: 'blue',
          sectionId: 's-blue',
        ),
      );
      await tester.runAsync(pumpEventQueue);
      await tester.pump();

      await tester.tap(find.text(tester.l10n.shopOpen));
      await tester.pump();

      expect(find.text('Weapons for Commander'), findsOneWidget);
      expect(find.text('Rifle · 100 w€'), findsOneWidget);
    });

    testWidgets('M7.6 the bar of the selected unit on the field has a store '
        'icon that says what it does, and presses it', (tester) async {
      when(() => cubit.state)
          .thenReturn(_playing.copyWith(selectedId: () => 'c-1'));
      cubit
        ..slots = _slots
        ..storePlan = const RecalledAfter(Duration(hours: 6));
      await pump(tester);
      await storageSees(tester, cubit.state.units);

      // One in the Units tab, one in the bar of the unit, as a tooltip.
      expect(find.textContaining('Recall'), findsOneWidget);
      expect(find.byTooltip('Recall (6.0 h)'), findsOneWidget);
    });

    testWidgets(
      'M7.1 Centre looks at the section again, and selects from its list',
      (tester) async {
        await pump(tester);
        final above = world.cameras.first as TopDownCamera
          ..target = Vector3(900, 0, 900);
        await tester.tap(find.text(tester.l10n.battleCentre));
        await tester.pump();

        final at = worldOf(blueCommander.position!);
        expect(above.target.x, closeTo(at.x, 1e-9));
        expect(above.target.z, closeTo(at.z, 1e-9));

        await tester.tap(find.text('commander · HP 200/200 · AP 30.0'));
        verify(() => cubit.add(const BattleUnitSelected('c-1'))).called(1);
      },
    );

    testWidgets('the Centre button of a unit looks at that unit and keeps the '
        'zoom', (tester) async {
      await pump(tester);
      final above = world.cameras.first as TopDownCamera
        ..target = Vector3(900, 0, 900)
        ..distance = 321;

      await tester.tap(find.byTooltip('Centre on commander'));
      await tester.pump();

      final at = worldOf(blueCommander.position!);
      expect(above.target.x, closeTo(at.x, 1e-9));
      expect(above.target.z, closeTo(at.z, 1e-9));
      expect(above.distance, 321);
    });

    testWidgets('a unit that is not on the field has nothing to centre on', (
      tester,
    ) async {
      const carried = UnitView(
        unitId: 'c-2',
        unitType: 'jeep',
        sectionId: 's-blue',
        team: 'blue',
        hp: 100,
        maxHp: 100,
        private: UnitPrivate(
          sightRangeM: 60,
          place: UnitPlace.carried,
          ap: ApView(value: 10, at: Duration(hours: 1), perHour: 1, max: 30),
          morale: 100,
          rounds: 0,
          xpEarned: 0,
          xpUnspent: 0,
        ),
      );
      when(() => cubit.state).thenReturn(
        _playing.copyWith(units: {'c-1': blueCommander, 'c-2': carried}),
      );
      await pump(tester);

      final button = tester.widget<IconButton>(
        find.widgetWithIcon(IconButton, Icons.my_location).last,
      );
      expect(button.onPressed, isNull);
      expect(find.text('jeep · HP 100/100 · AP 30.0'), findsOneWidget);
    });

    testWidgets(
      'decision 5 pans, zooms and turns the top-down view with the mouse, '
      'fingers and keys',
      (tester) async {
        when(() => cubit.state)
            .thenReturn(_playing.copyWith(selectedId: () => 'c-1'));
        await pump(tester);

        await tester.dragFrom(const Offset(400, 300), const Offset(50, 0));
        await tester.sendEventToBinding(
          const PointerScrollEvent(
            position: Offset(400, 300),
            scrollDelta: Offset(0, 100),
          ),
        );
        for (final key in [
          LogicalKeyboardKey.arrowLeft,
          LogicalKeyboardKey.arrowRight,
          LogicalKeyboardKey.arrowUp,
          LogicalKeyboardKey.arrowDown,
          LogicalKeyboardKey.keyQ,
          LogicalKeyboardKey.keyE,
          LogicalKeyboardKey.equal,
          LogicalKeyboardKey.minus,
          LogicalKeyboardKey.keyZ,
        ]) {
          await tester.sendKeyEvent(key);
        }
        // Far away too, only the selected unit is named.
        await tester.sendEventToBinding(
          const PointerScrollEvent(
            position: Offset(400, 300),
            scrollDelta: Offset(0, 2000),
          ),
        );
        await tester.pump();
        await tester.sendKeyEvent(LogicalKeyboardKey.escape);

        verify(() => cubit.add(const BattleEscaped())).called(1);
        expect(find.byKey(const ValueKey('unit-label-c-1')), findsOneWidget);
        expect(find.byKey(const ValueKey('unit-label-r-1')), findsNothing);
      },
    );
    group('seen from a unit', () {
      FirstPersonCamera eyes() => world.camera! as FirstPersonCamera;

      /// Plays from above, then enters the commander's eyes.
      Future<void> enter(WidgetTester tester) async {
        when(() => cubit.state).thenReturn(_fromAbove);
        await pump(tester);
        await show(tester, _fromCommander);
      }

      testWidgets('does not ask the view for the keys back when the view went '
          'while the settings were open', (tester) async {
        await pump(tester);

        await tester.tap(find.byTooltip(tester.l10n.settingsOpen));
        await tester.pumpAndSettle();
        // Under the settings page, the view goes: the battle is left.
        tester
            .state<NavigatorState>(find.byType(Navigator))
            .pushAndRemoveUntil(
              MaterialPageRoute<void>(builder: (_) => const SizedBox()),
              (_) => false,
            );
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        expect(find.byType(BattleView), findsNothing);
      });

      testWidgets('a unit looks around with them', (tester) async {
        await settings.rebind(BattleCommand.turnLeft, LogicalKeyboardKey.keyA);
        await settings.rebind(BattleCommand.back, LogicalKeyboardKey.keyB);
        await enter(tester);
        final yaw = eyes().yaw;

        await tester.sendKeyEvent(LogicalKeyboardKey.keyQ);
        expect(eyes().yaw, yaw);
        await tester.sendKeyEvent(LogicalKeyboardKey.keyA);
        expect(eyes().yaw, isNot(yaw));
        expect(find.textContaining('B or the eye button'), findsOneWidget);

        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        verifyNever(() => cubit.add(const BattleFirstPersonLeft()));
        await tester.sendKeyEvent(LogicalKeyboardKey.keyB);
        verify(() => cubit.add(const BattleFirstPersonLeft())).called(1);
      });

      testWidgets(
        'decision 5 sees through the eyes of the unit the state names, and '
        'goes back to the camera it left',
        (tester) async {
          when(() => cubit.state).thenReturn(_fromAbove);
          await pump(tester);
          final above = world.camera;
          expect(above, isA<TopDownCamera>());
          expect(sceneCamera, same(above));

          await show(tester, _fromCommander);

          expect(eyes().unitId, 'c-1');
          expect(sceneCamera, same(world.camera));
          expect(sceneCamera.insideUnit, 'c-1');

          await show(tester, _fromAbove);

          expect(world.camera, same(above));
          expect(sceneCamera, same(above));
          expect(sceneCamera.insideUnit, isNull);
        },
      );

      testWidgets(
        'decision 235 the eye sits at the top of the unit hit volume, where '
        'the unit is drawn, and follows it',
        (tester) async {
          await enter(tester);
          final height = bodies.eyeHeightOf('commander')!;
          final feet = world.drawn['c-1']!;

          expect(eyes().eyeHeightM, height);
          expect(eyes().position.y, closeTo(feet.y + height, 1e-5));
          expect(eyes().position.x, feet.x);
          expect(eyes().position.z, feet.z);

          // The unit glides: the eyes go where it is drawn on each frame.
          world.drawn['c-1'] = Vector3(feet.x + 5, feet.y + 1, feet.z - 5);
          tick(0.1);
          await tester.pump();

          expect(eyes().position.x, feet.x + 5);
          expect(eyes().position.y, closeTo(feet.y + 1 + height, 1e-5));
          expect(eyes().position.z, feet.z - 5);
        },
      );

      testWidgets('decision 237 entering first person draws the same units as '
          'top-down', (tester) async {
        when(() => cubit.state).thenReturn(_fromAbove);
        await pump(tester);
        final before = {...world.drawn};
        expect(before.keys, unorderedEquals(['c-1', 's-2', 'r-1']));

        await show(tester, _fromCommander);
        expect(world.drawn, before);

        await show(tester, _fromAbove);
        expect(world.drawn, before);

        // Another section's unit the section stops seeing is not drawn
        // from the eyes either.
        await show(
          tester,
          _fromCommander.copyWith(
            units: {'c-1': _eyesCommander, 's-2': _eyesSoldier},
          ),
        );
        expect(world.drawn.keys, unorderedEquals(['c-1', 's-2']));
      });

      testWidgets('decision 5 faces where the overview faced', (tester) async {
        when(() => cubit.state).thenReturn(_fromAbove);
        await pump(tester);
        await tester.sendKeyEvent(LogicalKeyboardKey.keyE);
        await tester.sendKeyEvent(LogicalKeyboardKey.keyE);

        await show(tester, _fromCommander);

        expect(eyes().yaw, closeTo(30 * 3.141592653589793 / 180, 1e-9));
        expect(eyes().pitch, 0);
      });

      testWidgets('decision 5 looks around with a drag, the arrows and Q/E', (
        tester,
      ) async {
        await enter(tester);

        await tester.dragFrom(const Offset(400, 300), const Offset(100, -40));
        await tester.pump();
        final dragged = eyes().yaw;
        // The touch slop takes the first pixels of the drag.
        expect(dragged, inInclusiveRange(0.3, 0.5));
        expect(eyes().pitch, greaterThan(0));

        await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
        expect(eyes().yaw, greaterThan(dragged));
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
        expect(eyes().yaw, closeTo(dragged, 1e-9));
        final level = eyes().pitch;
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
        expect(eyes().pitch, lessThan(level));
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
        expect(eyes().pitch, closeTo(level, 1e-9));
        await tester.sendKeyEvent(LogicalKeyboardKey.keyE);
        await tester.sendKeyEvent(LogicalKeyboardKey.keyQ);
        expect(eyes().yaw, closeTo(dragged, 1e-9));
      });

      testWidgets(
        'decision 5 does not zoom or pan the overview from a unit, and '
        'ignores the other keys',
        (tester) async {
          await enter(tester);
          final above = world.cameras.first as TopDownCamera;
          final distance = above.distance;
          final target = above.target.clone();
          final yaw = eyes().yaw;

          await tester.sendEventToBinding(
            const PointerScrollEvent(
              position: Offset(400, 300),
              scrollDelta: Offset(0, 100),
            ),
          );
          await tester.sendKeyEvent(LogicalKeyboardKey.equal);
          await tester.sendKeyEvent(LogicalKeyboardKey.keyZ);
          await tester.pump();

          expect(above.distance, distance);
          expect(above.target, target);
          expect(eyes().yaw, yaw);
        },
      );

      testWidgets('M7.17 Escape from a unit gives up an aiming before it goes '
          'back above', (tester) async {
        await enter(tester);
        await show(
          tester,
          _fromCommander.copyWith(aiming: () => UnitAction.move),
        );

        await tester.sendKeyEvent(LogicalKeyboardKey.escape);

        verify(() => cubit.add(const BattleEscaped())).called(1);
        verifyNever(() => cubit.add(const BattleFirstPersonLeft()));
      });

      testWidgets('decision 5 Escape goes back above and keeps the unit', (
        tester,
      ) async {
        await enter(tester);

        await tester.sendKeyEvent(LogicalKeyboardKey.escape);

        verify(() => cubit.add(const BattleFirstPersonLeft())).called(1);
        verifyNever(() => cubit.add(any(that: isA<BattleUnitSelected>())));
      });

      testWidgets(
        'decision 5 a tap from the eyes names the place of the ground ahead, '
        'and no place in the sky',
        (tester) async {
          await enter(tester);

          // Below the horizon, ahead of the eyes, above the panels.
          await tester.tapAt(const Offset(400, 360));
          final tap = lastTap();
          expect(tap.firstPerson, isTrue);
          final to = tap.pick.place!;
          expect(to.y, lessThan(_eyesCommander.position!.y));
          expect((to.x - _eyesCommander.position!.x).abs(), lessThan(5000));

          // The sky is no ground.
          await tester.tapAt(const Offset(400, 2));
          expect(lastTap().pick.place, isNull);
        },
      );

      testWidgets(
        'decision 5 a tap on another unit of the section selects it, and '
        'a tap where the unit stands selects nothing',
        (tester) async {
          await enter(tester);
          final view = world.camera!.view(
            tester.getSize(find.byType(BattleView)),
          );

          final soldier = view.project(world.drawn['s-2']! + Vector3(0, 3, 0))!;
          await tester.tapAt(soldier);
          // The unit the eyes are in is not picked from inside.
          expect(lastTap().pick.unitId, equals('s-2'));
        },
      );

      testWidgets('names no unit in sight, only the target, and not the unit '
          'it looks from', (tester) async {
        await enter(tester);

        // The soldier of the section and the red one are in sight.
        expect(find.byKey(const ValueKey('unit-label-s-2')), findsNothing);
        expect(find.byKey(const ValueKey('unit-label-r-1')), findsNothing);
        expect(find.byKey(const ValueKey('unit-label-c-1')), findsNothing);

        await show(tester, _fromCommander.copyWith(targetId: () => 'r-1'));
        expect(
          tester
              .widget<Text>(find.byKey(const ValueKey('unit-label-r-1')))
              .data,
          equals(
            tester.l10n.battleTarget(
              unitLabel(tester.l10n, const BattleNames(), redSoldier),
            ),
          ),
        );
        expect(find.byKey(const ValueKey('unit-label-c-1')), findsNothing);
      });

      testWidgets(
        'M7.4 the bar offers the view from the unit, pressed from its eyes',
        (tester) async {
          cubit.slots = _slots;
          when(() => cubit.state).thenReturn(_fromAbove);
          await pump(tester);

          await tester.tap(find.byTooltip('Unit view'));
          verify(() => cubit.add(const BattleActionChosen(UnitAction.view)))
              .called(1);
          expect(
            tester
                .widget<IconButton>(
                  find.widgetWithIcon(IconButton, Icons.visibility),
                )
                .isSelected,
            isFalse,
          );

          await show(tester, _fromCommander);

          // The AP between updates stays on the unit card.
          expect(find.text('HP 200 / 200'), findsOneWidget);
          expect(find.textContaining('Drag to look'), findsOneWidget);
          expect(find.textContaining('Drag to pan'), findsNothing);
          expect(
            tester
                .widget<IconButton>(
                  find.widgetWithIcon(IconButton, Icons.visibility),
                )
                .isSelected,
            isTrue,
          );
          await tester.tap(find.byTooltip('Unit view'));
          verify(() => cubit.add(const BattleActionChosen(UnitAction.view)))
              .called(1);
        },
      );

      testWidgets('M7.4 offers no view from a unit that is not on the field', (
        tester,
      ) async {
        when(() => cubit.state).thenReturn(
          _fromAbove.copyWith(
            units: {'s-1': storedSoldier, 'r-1': redSoldier},
            selectedId: () => 's-1',
          ),
        );
        await pump(tester);

        expect(find.text('Soldier'), findsOneWidget);
        expect(find.text('HP 100 / 100'), findsOneWidget);
        // No bar: only the storage panel acts on a stored unit.
        expect(find.byTooltip('Unit view'), findsNothing);
      });

      testWidgets('M7.4 the buttons and the help are in French', (
        tester,
      ) async {
        cubit.slots = _slots;
        when(() => cubit.state).thenReturn(_fromAbove);
        await pump(tester, locale: const Locale('fr'));
        expect(find.byTooltip('Vue de l’unité'), findsOneWidget);
        expect(find.textContaining('Glisser pour déplacer'), findsOneWidget);

        await show(tester, _fromCommander);

        expect(find.text('Commandant'), findsOneWidget);
        expect(find.text('PV 200 / 200'), findsOneWidget);
        expect(find.textContaining('Glisser pour regarder'), findsOneWidget);
      });

      testWidgets('M7.4 stays above for a unit type the app has no body for', (
        tester,
      ) async {
        final log = LogCapture();
        addTearDown(log.cancel);
        when(() => cubit.state).thenReturn(_fromAbove);
        await pump(tester, unitBodies: const UnitBodies({}));

        await show(tester, _fromCommander);

        verify(() => cubit.add(const BattleFirstPersonLeft())).called(1);
        expect(world.camera, isA<TopDownCamera>());
        expect(sceneCamera, isA<TopDownCamera>());
        expect(log.lines, [
          'WARNING first person unavailable: no body for the unit type',
        ]);
        // Decision 237: the record names no unit.
        expect(log.texts.single, isNot(contains('c-1')));
        expect(log.texts.single, isNot(contains('commander')));
      });
    });
  });

  group('$BattleView over a recorded stream', () {
    testWidgets('decision 237 draws and lists only what the section sees', (
      tester,
    ) async {
      // Section 2 in fog: the units of section 1 it does not see.
      final own = FakeHost.recorded('fog_s-1_host').view;
      final fog = FakeHost.recorded('fog_s-2_host').view;
      final seen = {for (final unit in fog.units) unit.unitId};
      final hidden = {
        for (final unit in own.units)
          if (unit.sectionId == 's-1' && !seen.contains(unit.unitId))
            unit.unitId,
      };
      expect(hidden, isNotEmpty, reason: 'section 2 must miss some');

      final host = FakeHost.recorded('fog_s-2');
      final cubit = (await tester.runAsync(() async => realBattleBloc(host)))!;
      final storage = realStorageBloc(cubit);
      closeAfter(storage);
      final fogOfBattle = realFogBloc(cubit);
      closeAfter(fogOfBattle);
      final alerts = realAlertsBloc(cubit);
      final effects = realEffectsBloc(cubit);
      closeAfter(effects);
      closeAfter(alerts);
      addTearDown(cubit.close);
      // The real blocs follow the view before it comes.
      await tester.pump();
      await tester.runAsync(() async {
        await cubit.run(const BattleSubscriptionRequested());
        await pumpEventQueue(times: 500);
      });
      final world = FakeWorld(map);

      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: appLocalizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: withClock(
            repositoryOf(cubit),
            child: MultiBlocProvider(
              providers: [
                BlocProvider<StorageBloc>.value(value: storage),
                BlocProvider<FogBloc>.value(value: fogOfBattle),
                BlocProvider<AlertsBloc>.value(value: alerts),
                BlocProvider<BattleEffectsBloc>.value(value: effects),
                BlocProvider<BattleBloc>.value(value: cubit),
                BlocProvider<NamesCubit>.value(value: namesCubit()),
                BlocProvider<SettingsCubit>.value(value: realSettings()),
              ],
              child: BattleView(
                battleName: 'saint_lo_1km',
                map: map,
                bodies: bodies,
                world: world,
                sceneBuilder: (_, _, _, _) => const SizedBox.expand(),
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      expect(cubit.state.status, BattleStatus.playing);
      expect(world.drawn.keys, isNotEmpty);
      expect(world.drawn.keys.toSet().difference(seen), isEmpty);
      expect(world.drawn.keys.toSet().intersection(hidden), isEmpty);
      // The list names the section's own units on the field and no other,
      // and the HQ of its team.
      expect(
        find.textContaining(' · HP '),
        findsNWidgets(
          1 +
              fog.units
                  .where(
                    (unit) =>
                        unit.sectionId == host.sectionId &&
                        unit.private?.place != UnitPlace.stored,
                  )
                  .length,
        ),
      );
    });
  });
}
