import 'package:battle_protocol/battle_protocol.dart';
import 'package:battle_rules/battle_rules.dart'
    show drawnSectionName, drawnUnitName;
import 'package:battle_team/battle/battle.dart';
import 'package:battle_team/battle/orders/place_menu.dart';
import 'package:battle_team/battle/orders/unit_action.dart';
import 'package:battle_team/battle/widgets/action_icons.dart';
import 'package:battle_team/battle/widgets/active_unit_display.dart';
import 'package:battle_team/battle/widgets/phone_button.dart';
import 'package:battle_team/battle/widgets/phone_order_status.dart';
import 'package:battle_team/battle/widgets/teammate_card.dart';
import 'package:battle_team/battle/widgets/unit_meter.dart';
import 'package:battle_team/l10n/l10n.dart';
import 'package:battle_team/names/names.dart';
import 'package:battle_team/storage/bloc/storage_bloc.dart';
import 'package:battle_team/unit_stats/view/unit_stats_sheet.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/fake_host.dart';
import '../../helpers/helpers.dart';
import '../../helpers/move_previewer.dart';
import '../../helpers/real_battle.dart';

SectionView _view({List<UnitView> extra = const []}) => SectionView(
  weather: 'clear',
  at: armedView.at,
  // 1,500 section XP: level 3 (UNIT-15).
  section: const SectionPrivate(
    storagePlaceId: 'hq-blue',
    money: 0,
    xp: 1500,
    storedWeapons: ['machine_gun'],
  ),
  units: [
    blueCommander,
    ownUnit('u-1', x: 505, y: 60, xp: 12.5),
    ownUnit('g-1', type: 'mortar', weapon: 'mortar', rounds: 1, x: 505, y: 60),
    ownUnit('s-1', type: 'scout', place: UnitPlace.stored),
    redSoldier,
    blueHq,
    ...extra,
  ],
  relics: const [],
  world: armedView.world,
);

void main() {
  group("a phone's widgets", () {
    late FakeHost host;
    late BattleBloc cubit;
    late StorageBloc storage;

    Future<void> pump(
      WidgetTester tester,
      Widget child, {
      String? select,
      Locale? locale,
      bool started = true,
      BattleNames names = const BattleNames(),
      String? manager,
      List<UnitView> extra = const [],
    }) async {
      host = FakeHost(
        view: _view(extra: extra),
        manager: manager,
      );
      cubit = (await tester.runAsync(
        () async => realBattleBloc(host, previewer: testMovePreviewer()),
      ))!;
      addTearDown(cubit.close);
      storage = realStorageBloc(cubit);
      closeAfter(storage);
      if (started) {
        await tester.runAsync(() async {
          await cubit.run(const BattleSubscriptionRequested());
          await pumpEventQueue(times: 500);
        });
        await tester.runAsync(() => cubit.run(BattleUnitSelected(select)));
      }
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
                  child: Align(alignment: Alignment.topLeft, child: child),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
    }

    Widget display({
      String? guild = 'The Owls',
      String? player = 'Toto',
      void Function(Position at)? onCentre,
      VoidCallback? onSurroundings,
    }) => ActiveUnitDisplay(
      battleName: 'saint_lo_1km',
      playerName: player,
      guildName: guild,
      onCentre: onCentre,
      onSurroundings: onSurroundings,
      panel: (child) => child,
    );

    group(ActiveUnitDisplay, () {
      testWidgets('shows the battle, the team, the player, the section, the '
          'guild, and the selected unit with its place, HP, AP, morale, '
          'level and XP earned', (tester) async {
        await pump(tester, display(), select: 'u-1');

        expect(find.text('saint_lo_1km - blue'), findsOneWidget);
        expect(find.textContaining('Toto - '), findsOneWidget);
        expect(find.text('Section level 3'), findsOneWidget);
        expect(find.text('Guild: The Owls'), findsOneWidget);
        expect(find.text('${drawnUnitName('u-1')} (Soldier)'), findsOneWidget);
        expect(find.text('Position 505 m, 60 m'), findsOneWidget);
        expect(find.text('HP 100 / 100'), findsOneWidget);
        expect(find.text('AP 30 / 30'), findsOneWidget);
        expect(find.text('Morale 50 / 100'), findsOneWidget);
        expect(find.text('Level 1'), findsOneWidget);
        expect(find.text('XP earned 12.5'), findsOneWidget);
        expect(find.byType(LinearProgressIndicator), findsNWidgets(3));
      });

      testWidgets("decision 270 shows a teammate's unit with its level, and "
          'neither its meters nor a rename button', (tester) async {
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
        await pump(tester, display(), select: 'm-1', extra: const [mate]);

        expect(find.byType(TeammateCard), findsOneWidget);
        expect(find.text(tester.l10n.activeUnitLevel(5)), findsOneWidget);
        expect(find.byType(UnitMeter), findsNothing);
        // Only the player's own section has its rename button.
        expect(find.byType(RenameButton), findsOneWidget);
      });

      testWidgets('has no guild line without a guild, and only the section '
          'without a player name', (tester) async {
        await pump(tester, display(guild: null, player: null), select: 'u-1');

        expect(find.textContaining('Guild'), findsNothing);
        expect(find.textContaining('Toto'), findsNothing);
        expect(find.textContaining(' - '), findsOneWidget);
      });

      testWidgets('UNIT-46 names the section by its drawn name', (
        tester,
      ) async {
        await pump(tester, display(), select: 'u-1');

        expect(
          find.text('Toto - ${drawnSectionName('s-blue')}'),
          findsOneWidget,
        );
      });

      testWidgets('UNIT-45, UNIT-46 shows the names the player gave, each '
          'with its rename button', (tester) async {
        await pump(
          tester,
          display(),
          select: 'u-1',
          names: const BattleNames({
            's-blue': SectionNames(name: 'Blue One', units: {'u-1': 'Big Joe'}),
          }),
        );

        expect(find.text('Toto - Blue One'), findsOneWidget);
        expect(find.text('Big Joe (Soldier)'), findsOneWidget);
        expect(find.byTooltip(tester.l10n.namesRenameSection), findsOneWidget);
        expect(find.byTooltip('Rename Big Joe'), findsOneWidget);
        // The section and its own selected unit, nothing of another player.
        expect(find.byType(RenameButton), findsNWidgets(2));
      });

      testWidgets("M7.33 a tap on the selected unit's name opens its stats, "
          'named without its type', (tester) async {
        await pump(
          tester,
          display(),
          select: 'u-1',
          names: const BattleNames({
            's-blue': SectionNames(units: {'u-1': 'Big Joe'}),
          }),
        );

        await tester.tap(find.text('Big Joe (Soldier)'));
        await tester.pumpAndSettle();
        expect(
          find.descendant(
            of: find.byType(UnitStatsSheet),
            matching: find.text('Big Joe'),
          ),
          findsOneWidget,
        );
      });

      testWidgets("M7.33 the HQ's stats are named by its type", (tester) async {
        await pump(tester, display(), select: 'hq-blue');

        await tester.tap(find.text('HQ'));
        await tester.pumpAndSettle();
        expect(
          find.descendant(
            of: find.byType(UnitStatsSheet),
            matching: find.text('HQ'),
          ),
          findsNWidgets(2),
        );
      });

      testWidgets('says no unit is selected, and shows no bar', (tester) async {
        await pump(tester, display());

        expect(find.text(tester.l10n.activeUnitNone), findsOneWidget);
        expect(find.byType(LinearProgressIndicator), findsNothing);
      });

      testWidgets('shows only the battle before the team is known', (
        tester,
      ) async {
        await pump(tester, display(), started: false);

        expect(find.text('saint_lo_1km'), findsOneWidget);
        expect(find.textContaining(' - '), findsNothing);
      });

      testWidgets('says a stored unit is stored, instead of a position', (
        tester,
      ) async {
        await pump(tester, display(), select: 's-1');

        expect(find.text('${drawnUnitName('s-1')} (Scout)'), findsOneWidget);
        expect(find.text('Stored'), findsOneWidget);
        expect(find.textContaining('Position'), findsNothing);
      });

      testWidgets('centres on the selected unit with its button', (
        tester,
      ) async {
        final centred = <Position>[];
        await pump(tester, display(onCentre: centred.add), select: 'u-1');

        await tester.tap(
          find.byTooltip('Centre on ${drawnUnitName('u-1')} (Soldier)'),
        );

        expect(centred, hasLength(1));
        expect(centred.single.x, 505);
        expect(centred.single.y, 60);
      });

      testWidgets('has no centre button without a unit on the field, or '
          'without a callback', (tester) async {
        await pump(tester, display(onCentre: (_) {}), select: 's-1');
        expect(find.byIcon(Icons.my_location), findsNothing);

        await pump(tester, display(onCentre: (_) {}));
        expect(find.byIcon(Icons.my_location), findsNothing);

        await pump(tester, display(), select: 'u-1');
        expect(find.byIcon(Icons.my_location), findsNothing);
      });

      testWidgets('has the button that lists what is around a unit on the '
          'field, and not around a stored one', (tester) async {
        var opened = 0;
        final shown = display(onSurroundings: () => opened++);
        await pump(tester, shown, select: 'u-1');

        await tester.tap(
          find.byTooltip(
            tester.l10n.surroundingsTitle('${drawnUnitName('u-1')} (Soldier)'),
          ),
        );
        expect(opened, equals(1));

        await pump(tester, shown, select: 's-1');
        expect(find.byIcon(surroundingsIcon), findsNothing);
      });

      testWidgets('HQ-33 a stored unit has the button that deploys it, '
          'once confirmed', (tester) async {
        await pump(tester, display(onCentre: (_) {}), select: 's-1');
        await tester.runAsync(() => pumpEventQueue(times: 500));
        await tester.pump();

        final deploy = find.byTooltip('Deploy ${drawnUnitName('s-1')} (Scout)');
        expect(deploy, findsOneWidget);
        await tester.tap(deploy);
        await openDialog(tester);
        expect(host.orders, isEmpty);
        await tester.tap(find.text(tester.l10n.orderPreviewConfirm));
        await tester.pump();
        await tester.runAsync(() => pumpEventQueue(times: 500));

        expect(host.orders, [const Deploy(unitId: 's-1')]);
      });

      testWidgets('HQ-33 a unit on the field or the HQ has no '
          'deploy button', (tester) async {
        await pump(tester, display(), select: 'u-1');
        expect(find.byIcon(deployIcon), findsNothing);

        await pump(tester, display(), select: 'hq-blue');
        expect(find.byIcon(deployIcon), findsNothing);
      });

      testWidgets("HQ-09 decision 263 shows the team's HQ when it is the "
          'selection, and centres on it', (tester) async {
        final centred = <Position>[];
        await pump(tester, display(onCentre: centred.add), select: 'hq-blue');

        expect(find.text(tester.l10n.unitTypeName('hq')), findsOneWidget);
        expect(find.text(tester.l10n.hqCardOtherManages), findsOneWidget);
        expect(find.text('HP 200 / 200'), findsOneWidget);
        // Q-HQ-19: no section names it; its section's name stays.
        expect(
          find.byWidgetPredicate(
            (widget) => widget is RenameButton && widget.unitId != null,
          ),
          findsNothing,
        );

        await tester.tap(find.byTooltip(tester.l10n.unitsCentreOn('HQ')));
        expect(centred.single.x, 505);
        expect(centred.single.y, 55);
      });

      testWidgets("HQ-50 its manager reads the answer to the HQ's heal", (
        tester,
      ) async {
        await pump(tester, display(), select: 'hq-blue', manager: 'bt-blue');
        expect(find.text(tester.l10n.hqCardYouManage), findsOneWidget);

        await tester.runAsync(
          () => cubit.run(const BattleActionChosen(UnitAction.heal)),
        );
        await tester.runAsync(
          () => cubit.run(const BattleAimed(AimPoint(unitId: 'u-1'))),
        );
        await tester.runAsync(() => cubit.run(const BattleConfirmed()));
        await tester.runAsync(() => pumpEventQueue(times: 500));
        await tester.pump();

        // The HQ heals as a unit does: its answer is the heal's (decision
        // 265).
        expect(
          find.textContaining(
            tester.l10n.battleOrderName('heal'),
            findRichText: true,
          ),
          findsOneWidget,
        );
      });

      testWidgets('folds to its first line and the unit, and unfolds', (
        tester,
      ) async {
        await pump(tester, display(), select: 'u-1');

        await tester.tap(find.text('saint_lo_1km - blue'));
        await tester.pump();
        expect(find.text('saint_lo_1km - blue'), findsOneWidget);
        expect(find.text('${drawnUnitName('u-1')} (Soldier)'), findsOneWidget);
        expect(find.text('HP 100 / 100'), findsNothing);
        expect(find.textContaining('Guild'), findsNothing);

        await tester.tap(find.text('saint_lo_1km - blue'));
        await tester.pump();
        expect(find.text('HP 100 / 100'), findsOneWidget);
      });

      testWidgets('its fold header is as tall as a finger and folds from '
          'the keyboard', (tester) async {
        await pump(tester, display(), select: 'u-1');
        final heading = find.text('saint_lo_1km - blue');
        final header = find.ancestor(
          of: heading,
          matching: find.byType(InkWell),
        );

        expect(tester.getSize(header).height, greaterThanOrEqualTo(48));

        Focus.of(tester.element(heading)).requestFocus();
        await tester.pump();
        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        await tester.pump();
        expect(find.text('HP 100 / 100'), findsNothing);
      });

      testWidgets('speaks French', (tester) async {
        await pump(
          tester,
          display(),
          select: 'u-1',
          locale: const Locale('fr'),
        );

        expect(find.text('Guilde : The Owls'), findsOneWidget);
        expect(find.text('Moral 50 / 100'), findsOneWidget);
        expect(find.text('Position 505 m, 60 m'), findsOneWidget);
      });
    });

    group(PhoneOrderStatus, () {
      Widget status() => PhoneOrderStatus(panel: (child) => child);

      testWidgets('shows nothing while there is nothing to confirm or read', (
        tester,
      ) async {
        await pump(tester, status(), select: 'g-1');

        expect(find.byType(Text), findsNothing);
      });

      testWidgets("HQ-50 shows the HQ's heal to confirm", (tester) async {
        await pump(tester, status(), select: 'hq-blue', manager: 'bt-blue');
        await tester.runAsync(
          () => cubit.run(const BattleActionChosen(UnitAction.heal)),
        );
        await tester.runAsync(
          () => cubit.run(const BattleAimed(AimPoint(unitId: 'u-1'))),
        );
        await tester.pump();

        expect(
          find.widgetWithText(FilledButton, tester.l10n.orderPreviewConfirm),
          findsOneWidget,
        );
      });

      testWidgets('shows the order to confirm', (tester) async {
        await pump(tester, status(), select: 'g-1');
        await tester.runAsync(
          () => cubit.run(const BattleActionChosen(UnitAction.pound)),
        );
        await tester.runAsync(
          () => cubit.run(
            BattleAimed(AimPoint(place: Position.metres(600, 100, 0))),
          ),
        );
        await tester.pump();

        expect(find.text('Pound this place'), findsOneWidget);
        expect(
          find.widgetWithText(FilledButton, tester.l10n.orderPreviewConfirm),
          findsOneWidget,
        );
      });

      testWidgets('shows what the host answered', (tester) async {
        await pump(tester, status(), select: 'g-1');
        await tester.runAsync(
          () => cubit.run(const BattleActionChosen(UnitAction.pound)),
        );
        await tester.runAsync(
          () => cubit.run(
            BattleAimed(AimPoint(place: Position.metres(600, 100, 0))),
          ),
        );
        await tester.runAsync(() => cubit.run(const BattleConfirmed()));
        await tester.runAsync(() => pumpEventQueue(times: 500));
        await tester.pump();

        expect(
          find.textContaining('accepted', findRichText: true),
          findsOneWidget,
        );
      });

      testWidgets("announces the host's answer to a screen reader", (
        tester,
      ) async {
        final semantics = tester.ensureSemantics();
        await pump(tester, status(), select: 'g-1');
        await tester.runAsync(
          () => cubit.run(const BattleActionChosen(UnitAction.pound)),
        );
        await tester.runAsync(
          () => cubit.run(
            BattleAimed(AimPoint(place: Position.metres(600, 100, 0))),
          ),
        );
        await tester.runAsync(() => cubit.run(const BattleConfirmed()));
        await tester.runAsync(() => pumpEventQueue(times: 500));
        await tester.pump();

        expect(
          tester.getSemantics(
            find.textContaining('accepted', findRichText: true),
          ),
          isSemantics(isLiveRegion: true),
        );
        semantics.dispose();
      });
    });

    group(PhoneButton, () {
      testWidgets('is a 56 px button with its label, which a tap presses', (
        tester,
      ) async {
        var pressed = 0;
        await pump(
          tester,
          PhoneButton.icon(
            label: 'Do it',
            icon: Icons.settings,
            onPressed: () => pressed++,
          ),
        );

        expect(tester.getSize(find.byType(InkWell)), const Size.square(56));
        expect(find.byTooltip('Do it'), findsOneWidget);
        await tester.tap(find.byIcon(Icons.settings));
        expect(pressed, 1);
        expect(find.bySemanticsLabel('Do it'), findsOneWidget);
      });

      testWidgets('holds the picture of the action button', (tester) async {
        await pump(
          tester,
          PhoneButton.picture(
            label: 'Actions',
            asset: 'assets/icons/action.png',
            pressed: true,
            onPressed: () {},
          ),
        );

        expect(find.byType(Image), findsOneWidget);
      });
    });
  });
}
