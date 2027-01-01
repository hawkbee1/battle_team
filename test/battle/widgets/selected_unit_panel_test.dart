import 'package:battle_protocol/battle_protocol.dart';
import 'package:battle_rules/battle_rules.dart' show drawnUnitName;
import 'package:battle_team/battle/battle.dart';
import 'package:battle_team/battle/orders/order_planner.dart';
import 'package:battle_team/battle/orders/place_menu.dart';
import 'package:battle_team/battle/orders/relic_pot.dart';
import 'package:battle_team/battle/orders/unit_action.dart';
import 'package:battle_team/battle/widgets/action_icons.dart';
import 'package:battle_team/battle/widgets/order_preview.dart';
import 'package:battle_team/battle/widgets/selected_unit_panel.dart';
import 'package:battle_team/battle/widgets/teammate_card.dart';
import 'package:battle_team/battle/widgets/unit_action_bar.dart';
import 'package:battle_team/battle/widgets/unit_card.dart';
import 'package:battle_team/l10n/l10n.dart';
import 'package:battle_team/names/names.dart';
import 'package:battle_team/storage/bloc/storage_bloc.dart';
import 'package:battle_team/unit_stats/view/unit_stats_sheet.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';

import '../../helpers/fake_host.dart';
import '../../helpers/helpers.dart';
import '../../helpers/move_previewer.dart';
import '../../helpers/real_battle.dart';

/// The blue section with a rifleman 5 m from its HQ, a mortar, a scout, a
/// medic, an engineer, a radio and an enemy 29.5 m off, and a relic.
SectionView _view({
  double ap = 30,
  List<WaitingOrder> waiting = const [],
  List<RelicView>? relics,
  List<UnitView> extra = const [],
}) => SectionView(
  weather: 'clear',
  at: armedView.at,
  section: armedView.section,
  units: [
    blueCommander,
    ownUnit('u-1', x: 505, y: 60, ap: ap, waiting: waiting),
    ownUnit('g-1', type: 'mortar', weapon: 'mortar', rounds: 1, x: 505, y: 60),
    ownUnit('s-1', type: 'scout', x: 505, y: 62),
    ownUnit('m-1', type: 'medic', x: 505, y: 64),
    ownUnit('e-1', type: 'engineer', x: 505, y: 66),
    ownUnit('r-9', type: 'radio', weapon: null, x: 505, y: 68),
    redSoldier,
    blueHq,
    ...extra,
  ],
  relics: relics ?? [relicAt(506, 61)],
  world: armedView.world,
);

void main() {
  group(SelectedUnitPanel, () {
    late FakeHost host;
    late BattleBloc cubit;
    late StorageBloc storage;

    Future<void> pump(
      WidgetTester tester, {
      SectionView? view,
      String select = 'u-1',
      Locale? locale,
      Direction Function()? aim,
      void Function(Position at)? onCentre,
      VoidCallback? onSurroundings,
      BattleNames names = const BattleNames(),
    }) async {
      host = FakeHost(view: view ?? _view());
      cubit = (await tester.runAsync(
        () async => realBattleBloc(host, previewer: testMovePreviewer()),
      ))!;
      storage = realStorageBloc(cubit);
      closeAfter(storage);
      addTearDown(cubit.close);
      // The real blocs follow the view before it comes.
      await tester.pump();
      await tester.runAsync(() async {
        await cubit.run(const BattleSubscriptionRequested());
        await pumpEventQueue(times: 500);
      });
      await tester.runAsync(() => cubit.run(BattleUnitSelected(select)));
      await tester.pumpWidget(
        MaterialApp(
          locale: locale,
          localizationsDelegates: appLocalizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: withClock(
              repositoryOf(cubit),
              child: MultiBlocProvider(
                providers: [
                  BlocProvider<BattleBloc>.value(value: cubit),
                  BlocProvider<NamesCubit>.value(value: namesCubit(names)),
                  BlocProvider<StorageBloc>.value(value: storage),
                ],
                child: RepositoryProvider.value(
                  value: testUnitStats(),
                  child: SingleChildScrollView(
                    child: SelectedUnitPanel(
                      aim: aim,
                      panel: (child) => child,
                      onCentre: onCentre,
                      onSurroundings: onSurroundings,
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

    Future<void> settle(WidgetTester tester) async {
      await tester.runAsync(() => pumpEventQueue(times: 500));
      await tester.pump();
    }

    /// The icon button of the bar with [tooltip].
    IconButton iconButton(WidgetTester tester, String tooltip) =>
        tester.widget<IconButton>(
          find.ancestor(
            of: find.byTooltip(tooltip),
            matching: find.byType(IconButton),
          ),
        );

    /// Tabs until the icon with [tooltip] has the keyboard focus.
    Future<void> tabTo(WidgetTester tester, String tooltip) async {
      final icon = find.descendant(
        of: find.byTooltip(tooltip),
        matching: find.byType(Icon),
      );
      for (var tab = 0; tab < 12; tab++) {
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pump();
        if (Focus.of(tester.element(icon)).hasPrimaryFocus) return;
      }
      fail('the keyboard never reached $tooltip');
    }

    Future<void> press(WidgetTester tester, String tooltip) async {
      await tester.tap(find.byTooltip(tooltip));
      await settle(tester);
    }

    testWidgets('M7.17 the card shows the type, the HP and the AP as bars, '
        'and the weapon', (tester) async {
      await pump(tester);

      expect(find.text('Soldier'), findsOneWidget);
      expect(find.text('HP 100 / 100'), findsOneWidget);
      expect(find.text('AP 30 / 30'), findsOneWidget);
      expect(find.text('Rifle · Rounds 10/10'), findsOneWidget);
      expect(find.byType(LinearProgressIndicator), findsNWidgets(2));
      expect(find.text(tester.l10n.unitCardWaiting), findsNothing);
    });

    testWidgets('UNIT-48 the card shows the level of an own unit', (
      tester,
    ) async {
      await pump(tester);

      expect(find.text(tester.l10n.activeUnitLevel(1)), findsOneWidget);
    });

    testWidgets("decision 270 a teammate's unit has its own card and no "
        'action bar', (tester) async {
      const mate = UnitView(
        unitId: 'm-1',
        unitType: 'soldier',
        sectionId: 's-green',
        team: 'blue',
        hp: 100,
        maxHp: 100,
        position: Position(50600, 6000, 3000),
        level: 5,
      );
      await pump(
        tester,
        view: _view(extra: const [mate]),
        select: 'm-1',
      );

      expect(find.byType(TeammateCard), findsOneWidget);
      expect(find.byType(UnitCard), findsNothing);
      expect(find.byType(UnitActionBar), findsNothing);
    });

    group('MAP-51 decision 267 the sight and the camouflage', () {
      testWidgets('the card of an own soldier shows its 10 m of camouflage '
          'beside its sight, read whole by a screen reader', (tester) async {
        final handle = tester.ensureSemantics();
        await pump(tester);

        expect(find.text('Sight 60 m · camouflage 10 m'), findsOneWidget);
        expect(
          find.bySemanticsLabel('Sight 60 metres, camouflage 10 metres'),
          findsOneWidget,
        );
        handle.dispose();
      });

      testWidgets("a tank's card shows its sight and no camouflage", (
        tester,
      ) async {
        final handle = tester.ensureSemantics();
        await pump(
          tester,
          view: _view(extra: [ownUnit('t-1', type: 'tank', x: 505, y: 70)]),
          select: 't-1',
        );

        expect(find.text('Sight 60 m'), findsOneWidget);
        expect(find.textContaining('camouflage'), findsNothing);
        expect(find.bySemanticsLabel('Sight 60 metres'), findsOneWidget);
        handle.dispose();
      });

      testWidgets('in French', (tester) async {
        await pump(tester, locale: const Locale('fr'));

        expect(find.text('Vue 60 m · camouflage 10 m'), findsOneWidget);
      });
    });

    testWidgets('Q-CBT-41 an order waiting for its weapon shows, and until '
        'when; it never waits for AP', (tester) async {
      await pump(
        tester,
        view: _view(
          waiting: [
            WaitingOrder(
              seq: 1,
              order: const Fire(unitId: 'u-1', targetId: 'r-1'),
              until: armedView.at + const Duration(seconds: 12),
            ),
            WaitingOrder(
              seq: 2,
              order: FireAtPosition(
                unitId: 'u-1',
                target: Position.metres(1, 1, 0),
              ),
              until: armedView.at + const Duration(minutes: 2),
            ),
            const WaitingOrder(
              seq: 3,
              order: Reload(unitId: 'u-1'),
              until: Duration(hours: 1, seconds: 1),
            ),
          ],
        ),
      );

      expect(find.text(tester.l10n.unitCardWaiting), findsOneWidget);
      expect(
        find.text('Fire at ${drawnUnitName('r-1')} (Soldier)'),
        findsOneWidget,
      );
      expect(find.textContaining('in 1'), findsWidgets);
      expect(find.text('Pound'), findsOneWidget);
      expect(find.text('order'), findsOneWidget);
      expect(find.text(tester.l10n.unitCardWaitingNote), findsOneWidget);
    });

    testWidgets('decision 237 a waiting order at a target the section does not '
        'see names the action only', (tester) async {
      await pump(
        tester,
        view: _view(
          waiting: const [
            WaitingOrder(
              seq: 1,
              order: Fire(unitId: 'u-1', targetId: 'unseen'),
              until: Duration(hours: 1, seconds: 30),
            ),
          ],
        ),
      );

      expect(find.text('Fire'), findsOneWidget);
      expect(find.textContaining('unseen'), findsNothing);
    });

    testWidgets('a waiting order at an HQ names it by its type', (
      tester,
    ) async {
      await pump(
        tester,
        view: _view(
          waiting: [
            const WaitingOrder(
              seq: 1,
              order: Fire(unitId: 'u-1', targetId: 'hq-blue'),
              until: Duration(hours: 1, seconds: 30),
            ),
          ],
        ),
      );

      expect(
        find.text(
          tester.l10n.orderPreviewTitle('fire', tester.l10n.unitTypeName('hq')),
        ),
        findsOneWidget,
      );
    });

    testWidgets('UNIT-45 the card shows the name the player gave his unit, '
        'with its rename button, and a waiting shot the name of its enemy '
        'target', (tester) async {
      await pump(
        tester,
        view: _view(
          waiting: const [
            WaitingOrder(
              seq: 1,
              order: Fire(unitId: 'u-1', targetId: 'r-1'),
              until: Duration(hours: 1, seconds: 30),
            ),
          ],
        ),
        names: const BattleNames({
          's-blue': SectionNames(units: {'u-1': 'Big Joe'}),
          's-red': SectionNames(units: {'r-1': 'Red Baron'}),
        }),
      );

      expect(find.text('Big Joe'), findsOneWidget);
      expect(find.byTooltip('Rename Big Joe'), findsOneWidget);
      expect(find.text('Fire at Red Baron (Soldier)'), findsOneWidget);
      // Only the player's own unit offers a rename.
      expect(find.byTooltip('Rename Red Baron'), findsNothing);
      expect(find.byType(RenameButton), findsOneWidget);
    });

    testWidgets("M7.33 a tap on the unit's name opens its stats, and the "
        'rename button still renames it', (tester) async {
      await pump(
        tester,
        names: const BattleNames({
          's-blue': SectionNames(units: {'u-1': 'Big Joe'}),
        }),
      );

      await tester.tap(find.text('Big Joe'));
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: find.byType(UnitStatsSheet),
          matching: find.text('Big Joe'),
        ),
        findsOneWidget,
      );
      await tester.tap(find.byType(CloseButton));
      await tester.pumpAndSettle();
      expect(find.byType(UnitStatsSheet), findsNothing);

      await tester.tap(find.byTooltip('Rename Big Joe'));
      await tester.pumpAndSettle();
      expect(find.byType(RenameDialog), findsOneWidget);
    });

    testWidgets("M7.17 a unit's bar has one icon per own action, each with "
        'its name as a tooltip', (tester) async {
      await pump(tester);

      for (final tooltip in [
        'Move',
        'Fire',
        'Reload',
        'Capture',
        'Push',
        'Unit view',
        'Store now',
      ]) {
        expect(find.byTooltip(tooltip), findsOneWidget, reason: tooltip);
      }
      // The soldier has no Pound, Heal or Observe.
      expect(find.byTooltip('Pound'), findsNothing);
      expect(find.byTooltip('Heal'), findsNothing);
      expect(find.byTooltip('Observe'), findsNothing);
    });

    testWidgets('M7.17 the mortar has Pound and no Fire, the scout Observe, '
        'the medic Heal, the engineer Repair and a Build that is off', (
      tester,
    ) async {
      await pump(tester, select: 'g-1');
      expect(find.byTooltip('Pound'), findsOneWidget);
      expect(find.byTooltip('Fire'), findsNothing);

      await tester.runAsync(() => cubit.run(const BattleUnitSelected('s-1')));
      await settle(tester);
      expect(find.byTooltip('Observe'), findsOneWidget);

      await tester.runAsync(() => cubit.run(const BattleUnitSelected('m-1')));
      await settle(tester);
      expect(find.byTooltip('Heal'), findsOneWidget);

      await tester.runAsync(() => cubit.run(const BattleUnitSelected('e-1')));
      await settle(tester);
      expect(find.byTooltip('Repair'), findsOneWidget);
      expect(
        find.byTooltip('Build: Choosing what to build comes later'),
        findsOneWidget,
      );
    });

    testWidgets('M7.17 an unarmed radio has no Fire, Reload or role action', (
      tester,
    ) async {
      await pump(tester, select: 'r-9');

      expect(find.byTooltip('Move'), findsOneWidget);
      expect(find.byTooltip('Fire'), findsNothing);
      expect(find.byTooltip('Reload'), findsNothing);
      expect(find.byTooltip('Capture'), findsNothing);
    });

    testWidgets('decision 245 an action beyond the AP is greyed and its '
        'tooltip says why', (tester) async {
      await pump(tester, view: _view(ap: 0.5));

      final fire = find.byTooltip('Fire: Not enough AP');
      expect(fire, findsOneWidget);
      expect(iconButton(tester, 'Fire: Not enough AP').onPressed, isNull);
      expect(find.byTooltip('Capture: Not enough AP'), findsOneWidget);
      // What costs no AP stays on.
      expect(iconButton(tester, 'Move').onPressed, isNotNull);
      expect(iconButton(tester, 'Reload').onPressed, isNotNull);

      await tester.tap(fire);
      await settle(tester);
      expect(cubit.state.aiming, isNull);
      expect(host.orders, isEmpty);
    });

    testWidgets('M7.17 choosing an icon puts the map in aiming mode; the icon '
        'is pressed, and pressing it again gives it up', (tester) async {
      await pump(tester);

      await press(tester, 'Move');
      expect(cubit.state.aiming, UnitAction.move);
      expect(iconButton(tester, 'Move').isSelected, isTrue);
      expect(host.orders, isEmpty);

      await press(tester, 'Move');
      expect(cubit.state.aiming, isNull);
      expect(iconButton(tester, 'Move').isSelected, isFalse);
    });

    testWidgets('M7.17 Reload happens at once, and Store sends the store '
        'order once confirmed', (tester) async {
      await pump(tester);

      await press(tester, 'Reload');
      await press(tester, tester.l10n.storageStoreNow);
      await openDialog(tester);
      expect(host.orders, [const Reload(unitId: 'u-1')]);

      await tester.tap(find.text(tester.l10n.orderPreviewConfirm));
      await tester.pump();
      await settle(tester);

      expect(host.orders, [
        const Reload(unitId: 'u-1'),
        const Store(unitId: 'u-1'),
      ]);
    });

    testWidgets('COMBAT-14 from the eyes of a unit Fire shoots along the aim', (
      tester,
    ) async {
      final aim = Direction.of(0, -1, 0.1);
      await pump(tester, aim: () => aim);
      await tester.runAsync(() => cubit.run(const BattleFirstPersonEntered()));
      await tester.pump();

      await press(tester, 'Fire');

      expect(host.orders.single, isA<FireAimed>());
      expect((host.orders.single as FireAimed).aim, aim);
      expect(cubit.state.aiming, isNull);
    });

    testWidgets('M7.17 the unit view is pressed from the eyes of the unit and '
        'presses back', (tester) async {
      await pump(tester);

      await press(tester, 'Unit view');
      expect(cubit.state.viewMode, const FirstPersonMode('u-1'));
      expect(iconButton(tester, 'Unit view').isSelected, isTrue);
      await press(tester, 'Unit view');
      expect(cubit.state.viewMode, isA<TopDownMode>());
    });

    testWidgets('M7.17 every action is reachable by keyboard: Tab goes '
        'through the icons, Enter presses one', (tester) async {
      await pump(tester);

      for (final tooltip in [
        'Move',
        'Fire',
        'Reload',
        'Capture',
        'Push',
        'Unit view',
        'Store now',
      ]) {
        await tabTo(tester, tooltip);
      }
    });

    testWidgets('M7.17 Enter presses the icon the keyboard reached', (
      tester,
    ) async {
      await pump(tester);

      await tabTo(tester, 'Fire');
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await settle(tester);

      expect(cubit.state.aiming, UnitAction.fire);
    });

    testWidgets('M7.17 every icon has a Semantics label with its name; an '
        'action that is off says why', (tester) async {
      final handle = tester.ensureSemantics();
      await pump(tester, view: _view(ap: 0.5));

      expect(
        tester.getSemantics(find.bySemanticsLabel('Move')),
        matchesSemantics(
          label: 'Move',
          isButton: true,
          isEnabled: true,
          hasEnabledState: true,
          hasTapAction: true,
          hasSelectedState: true,
        ),
      );
      expect(
        tester.getSemantics(find.bySemanticsLabel('Fire: Not enough AP')),
        matchesSemantics(
          label: 'Fire: Not enough AP',
          isButton: true,
          hasEnabledState: true,
          hasSelectedState: true,
        ),
      );
      expect(
        find.bySemanticsLabel('Actions of ${drawnUnitName('u-1')} (Soldier)'),
        findsOneWidget,
      );
      handle.dispose();
    });

    testWidgets('M7.17 the bar and the card are in French', (tester) async {
      await pump(tester, locale: const Locale('fr'), view: _view(ap: 0.5));

      for (final tooltip in [
        'Se déplacer',
        'Recharger',
        'Vue de l’unité',
        'Mettre en réserve',
        'Tirer : Pas assez de PA',
        'Capturer : Pas assez de PA',
        'Pousser : Pas assez de PA',
      ]) {
        expect(find.byTooltip(tooltip), findsOneWidget, reason: tooltip);
      }
      expect(find.text('Soldat'), findsOneWidget);
      expect(find.text('PV 100 / 100'), findsOneWidget);
    });

    testWidgets('M7.17 a pound shows its preview: the place, the cost and '
        'the zone it hits; Confirm sends the one shot', (tester) async {
      await pump(tester, select: 'g-1');
      await press(tester, 'Pound');
      await tester.runAsync(
        () => cubit.run(
          BattleAimed(AimPoint(place: Position.metres(600, 100, 0))),
        ),
      );
      await tester.pump();

      expect(find.text('Pound this place'), findsOneWidget);
      expect(find.textContaining('Distance 103 m'), findsOneWidget);
      expect(find.text('Cost 10 AP (30 now)'), findsOneWidget);
      expect(find.text('Impact zone: 6 m'), findsOneWidget);
      expect(host.orders, isEmpty);

      await tester.tap(
        find.widgetWithText(FilledButton, tester.l10n.orderPreviewConfirm),
      );
      await settle(tester);

      expect(host.orders.single, isA<FireAtPosition>());
    });

    testWidgets('M7.17 a refused preview has nothing to confirm, and says '
        'why; Cancel gives it up', (tester) async {
      await pump(tester, select: 'g-1');
      await press(tester, 'Pound');
      await tester.runAsync(
        () => cubit.run(
          BattleAimed(AimPoint(place: Position.metres(5000, 100, 0))),
        ),
      );
      await tester.pump();

      expect(find.text('Out of range'), findsOneWidget);
      expect(
        tester
            .widget<FilledButton>(
              find.widgetWithText(
                FilledButton,
                tester.l10n.orderPreviewConfirm,
              ),
            )
            .onPressed,
        isNull,
      );

      await tester.tap(find.widgetWithText(TextButton, tester.l10n.moveCancel));
      // The bloc lives in real time: let the event run, then rebuild.
      await tester.runAsync(pumpEventQueue);
      await tester.pump();
      expect(cubit.state.pendingAction, isNull);
      expect(find.text('Out of range'), findsNothing);
    });

    testWidgets('RELIC-05 a capture preview shows the cost and how full the '
        'pot is, and who is near it', (tester) async {
      await pump(
        tester,
        view: _view(
          relics: [
            relicAt(506, 61, capture: const CaptureView(ap: 25, potAp: 50)),
          ],
          extra: [redUnit('r-2', x: 506, y: 63)],
        ),
      );
      await press(tester, 'Capture');
      await tester.runAsync(
        () => cubit.run(const BattleAimed(AimPoint(relicId: 'relic-1'))),
      );
      await tester.pump();

      expect(find.text('Capture relic-1'), findsOneWidget);
      expect(find.textContaining('Cost 5 AP'), findsOneWidget);
      expect(find.text("Your team's pot 25 / 50 AP"), findsOneWidget);
      expect(find.text('5 more capture orders'), findsOneWidget);
      expect(find.textContaining('Your units within'), findsOneWidget);
      expect(
        find.textContaining('Enemies seen within 30 m: 1'),
        findsOneWidget,
      );
    });

    testWidgets('UNIT-34 an observation only wants confirming', (tester) async {
      await pump(tester, select: 's-1');
      await press(tester, 'Observe');

      expect(find.text('Observe'), findsWidgets);
      expect(find.textContaining('Cost'), findsOneWidget);
      expect(host.orders, isEmpty);

      await tester.tap(
        find.widgetWithText(FilledButton, tester.l10n.orderPreviewConfirm),
      );
      await settle(tester);

      expect(host.orders.single, isA<Observe>());
    });

    testWidgets('M7.8 a previewed move shows its cost; Confirm sends it', (
      tester,
    ) async {
      await pump(tester);
      await press(tester, 'Move');
      await tester.runAsync(
        () => cubit.run(
          BattleAimed(AimPoint(place: Position.metres(515, 70, 0))),
        ),
      );
      await tester.pump();

      expect(find.textContaining('Move: 10 AP of 30'), findsOneWidget);
      await tester.tap(find.text(tester.l10n.moveConfirm));
      await settle(tester);

      expect(host.orders.single, isA<Move>());
    });

    group('the centre icon', () {
      testWidgets('looks at the place of the unit on the field', (
        tester,
      ) async {
        final centred = <Position>[];
        await pump(tester, onCentre: centred.add);

        await press(tester, 'Centre on ${drawnUnitName('u-1')} (Soldier)');

        expect(centred, [cubit.state.units['u-1']!.position]);
        expect(host.orders, isEmpty);
      });

      testWidgets("shows for a teammate's unit too", (tester) async {
        const mate = UnitView(
          unitId: 'm-1',
          unitType: 'soldier',
          sectionId: 's-green',
          team: 'blue',
          hp: 100,
          maxHp: 100,
          position: Position(50600, 6000, 3000),
        );
        final centred = <Position>[];
        await pump(
          tester,
          view: _view(extra: const [mate]),
          select: 'm-1',
          onCentre: centred.add,
        );

        await tester.tap(find.byIcon(centreIcon));
        await settle(tester);

        expect(centred, [mate.position]);
      });

      testWidgets('is gone while the battle is seen from the eyes of the '
          'unit', (tester) async {
        await pump(tester, onCentre: (_) {});
        expect(find.byIcon(centreIcon), findsOneWidget);

        await tester.runAsync(
          () => cubit.run(const BattleFirstPersonEntered()),
        );
        await tester.pump();

        expect(find.byIcon(centreIcon), findsNothing);
      });

      testWidgets('is not offered with nothing to call', (tester) async {
        await pump(tester);

        expect(find.byIcon(centreIcon), findsNothing);
      });
    });

    group('the icon that lists what is around the unit', () {
      testWidgets('opens the list, and is named after the unit', (
        tester,
      ) async {
        var opened = 0;
        await pump(tester, onSurroundings: () => opened++);

        await press(
          tester,
          tester.l10n.surroundingsTitle('${drawnUnitName('u-1')} (Soldier)'),
        );

        expect(opened, equals(1));
      });

      testWidgets("is not there for a teammate's unit, which he does not "
          'order, nor with nothing to call', (tester) async {
        const mate = UnitView(
          unitId: 'm-1',
          unitType: 'soldier',
          sectionId: 's-green',
          team: 'blue',
          hp: 100,
          maxHp: 100,
          position: Position(50600, 6000, 3000),
        );
        await pump(
          tester,
          view: _view(extra: const [mate]),
          select: 'm-1',
          onSurroundings: () {},
        );
        expect(find.byIcon(surroundingsIcon), findsNothing);

        await pump(tester);
        expect(find.byIcon(surroundingsIcon), findsNothing);
      });
    });

    group('HQ-33 the deploy icon', () {
      const deploy = 'Deploy Big Joe (Soldier)';
      const names = BattleNames({
        's-blue': SectionNames(units: {'st-1': 'Big Joe'}),
      });

      /// The blue section with its commander on the field, room for more,
      /// and the stored soldier `st-1` with [ap].
      SectionView stored({double ap = 30}) => SectionView(
        weather: 'clear',
        at: armedView.at,
        section: armedView.section,
        units: [
          blueCommander,
          blueHq,
          ownUnit('st-1', place: UnitPlace.stored, ap: ap),
        ],
        relics: const [],
        world: armedView.world,
      );

      testWidgets('a stored unit has it instead of the bar and of the centre '
          'icon; it deploys once confirmed', (tester) async {
        await pump(
          tester,
          view: stored(),
          select: 'st-1',
          onCentre: (_) {},
          names: names,
        );
        await settle(tester);

        expect(find.byType(UnitActionBar), findsNothing);
        expect(find.byIcon(centreIcon), findsNothing);
        expect(iconButton(tester, deploy).onPressed, isNotNull);

        await press(tester, deploy);
        await openDialog(tester);
        expect(host.orders, isEmpty);
        await tester.tap(find.text(tester.l10n.orderPreviewConfirm));
        await tester.pump();
        await settle(tester);

        expect(host.orders, [const Deploy(unitId: 'st-1')]);
      });

      testWidgets('COMBAT-06 is off for a unit short of AP, and says why', (
        tester,
      ) async {
        await pump(tester, view: stored(ap: 4), select: 'st-1', names: names);
        await settle(tester);

        const off = '$deploy: Not enough AP';
        expect(iconButton(tester, off).onPressed, isNull);
        await tester.tap(find.byTooltip(off));
        await settle(tester);
        expect(host.orders, isEmpty);
      });

      testWidgets('a unit on the field has none', (tester) async {
        await pump(tester);

        expect(find.byIcon(deployIcon), findsNothing);
      });
    });

    testWidgets('M7.17 a refusal of the host shows on the card of its unit, '
        'and alone when none is selected', (tester) async {
      await pump(tester);
      host.refusal = 'not_enough_ap';
      await press(tester, 'Reload');
      expect(find.textContaining('reload refused: Not enough AP'), findsOne);

      await tester.runAsync(() => cubit.run(const BattleUnitSelected(null)));
      await tester.pump();
      expect(find.text('Soldier'), findsNothing);
      expect(find.textContaining('reload refused: Not enough AP'), findsOne);
    });

    testWidgets('M7.17 the answer to the last order shows on the card of '
        'its unit, and an order of no unit (the HQ) alone when none is '
        'selected', (tester) async {
      await pump(tester);
      await press(tester, 'Reload');
      expect(find.textContaining('reload accepted'), findsOneWidget);

      await tester.runAsync(() => cubit.run(const BattleUnitSelected(null)));
      await tester.pump();
      expect(find.text('Soldier'), findsNothing);
      // The answer was a unit's, so it shows with no unit.
      expect(find.textContaining('reload accepted'), findsOneWidget);
    });
  });

  group(OrderPreview, () {
    late MockBattleBloc cubit;

    setUp(() => cubit = MockBattleBloc());

    testWidgets('decision 251 a pot one order from full shows no countdown: '
        'that order captures the relic', (tester) async {
      final capturer = ownUnit('u-1', x: 505, y: 60);
      final relic = relicAt(
        506,
        61,
        capture: const CaptureView(ap: 45, potAp: 50),
      );
      when(() => cubit.state).thenReturn(
        BattleState(
          units: {capturer.unitId: capturer},
          relics: [relic],
          team: 'blue',
          sectionId: 's-blue',
          selectedId: 'u-1',
          aiming: UnitAction.capture,
          pendingAction: const PendingAction(
            action: UnitAction.capture,
            unitId: 'u-1',
            order: Capture(unitId: 'u-1', relicId: 'relic-1'),
            targetId: 'relic-1',
          ),
          pots: {
            'relic-1': RelicPot.of(
              relic: relic,
              team: 'blue',
              units: [capturer],
              preCheck: testPreCheck(),
            )!,
          },
        ),
      );

      await tester.pumpApp(
        MultiBlocProvider(
          providers: [
            BlocProvider<BattleBloc>.value(value: cubit),
            BlocProvider<NamesCubit>.value(value: namesCubit()),
          ],
          child: Scaffold(body: OrderPreview(id: capturer.unitId)),
        ),
      );

      expect(find.text(tester.l10n.relicPotOrders(1)), findsOneWidget);
      expect(find.textContaining('Yours in'), findsNothing);
      expect(find.textContaining('unless an enemy comes'), findsNothing);
    });
  });
}
