import 'dart:async';

import 'package:battle_map/battle_map.dart';
import 'package:battle_protocol/battle_protocol.dart';
import 'package:battle_rules/battle_rules.dart' show drawnUnitName;
import 'package:battle_team/battle/battle.dart';
import 'package:battle_team/battle/data/map_assets.dart';
import 'package:battle_team/battle/world/battle_space.dart';
import 'package:battle_team/clock/bloc/battle_clock_bloc.dart';
import 'package:battle_team/l10n/l10n.dart';
import 'package:battle_team/names/names.dart';
import 'package:battle_team/surroundings/model/surroundings.dart';
import 'package:battle_team/surroundings/view/surroundings_dialog.dart';
import 'package:battle_team/surroundings/widgets/place_form.dart';
import 'package:bloc_test/bloc_test.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';

import '../../helpers/helpers.dart';

void main() {
  late MapData map;

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    registerFallbackValue(const BattlePlaceMenuClosed());
    map = await loadMapAsset(rootBundle, 'saint_lo_1km');
  });

  group(SurroundingsDialog, () {
    late MockBattleBloc battle;

    setUp(() {
      battle = MockBattleBloc();
      when(() => battle.isClosed).thenReturn(false);
    });

    BattleState stateOf({
      String? selected = 'u-1',
      List<UnitView> units = const [],
      List<RelicView> relics = const [],
    }) => BattleState(
      status: BattleStatus.playing,
      team: 'blue',
      sectionId: 's-blue',
      selectedId: selected,
      units: {
        for (final unit in [ownUnit('u-1'), ...units]) unit.unitId: unit,
      },
      relics: relics,
    );

    Future<void> open(
      WidgetTester tester,
      BattleState state, {
      Stream<BattleState> then = const Stream.empty(),
      Size size = const Size(1000, 1400),
    }) async {
      tester.view
        ..physicalSize = size
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      whenListen(battle, then, initialState: state);
      await tester.pumpApp(
        Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () =>
                  showSurroundings(context, surface: TerrainSurface(map)),
              child: const Text('open'),
            ),
          ),
        ),
        blocs: [
          BlocProvider<BattleBloc>.value(value: battle),
          BlocProvider<BattleClockBloc>.value(value: clockAt(unitsNow)),
          BlocProvider<NamesCubit>.value(value: namesCubit()),
        ],
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
    }

    String named(String id) => '${drawnUnitName(id)} (Soldier)';

    testWidgets('says where the unit stands and, of each enemy, relic and '
        'friend, its distance, its direction and its coordinates', (
      tester,
    ) async {
      await open(
        tester,
        stateOf(
          units: [
            redUnit('r-1', x: 117, y: 83),
            hqUnit('blue', x: 100, y: 130),
          ],
          relics: [
            relicAt(40, 100),
            relicAt(100, 20, id: 'relic-2', owner: 'blue'),
            relicAt(190, 100, id: 'relic-3', owner: 'red'),
          ],
        ),
      );
      final l10n = tester.l10n;

      expect(find.text(l10n.surroundingsTitle(named('u-1'))), findsOneWidget);
      expect(find.text(l10n.surroundingsHere('100', '100')), findsOneWidget);
      expect(find.text('Enemies in sight: 1'), findsOneWidget);
      expect(find.text('Enemy ${named('r-1')}, team red'), findsOneWidget);
      expect(
        find.text('24 m north-east, x 117, y 83, HP 100 of 100'),
        findsOneWidget,
      );
      expect(find.text('Relics in sight: 3'), findsOneWidget);
      expect(
        find.text('60 m west, x 40, y 100, held by nobody'),
        findsOneWidget,
      );
      expect(
        find.text('80 m north, x 100, y 20, held by your team'),
        findsOneWidget,
      );
      expect(
        find.text('90 m east, x 190, y 100, held by team red'),
        findsOneWidget,
      );
      expect(find.text('Friends in sight: 1'), findsOneWidget);
      expect(
        find.text('30 m south, x 100, y 130, HP 200 of 200'),
        findsOneWidget,
      );
    });

    test('has the words of every direction, in English and in French', () {
      for (final (language, words) in [
        (
          'en',
          {
            CompassPoint.north: '24 m north',
            CompassPoint.northEast: '24 m north-east',
            CompassPoint.east: '24 m east',
            CompassPoint.southEast: '24 m south-east',
            CompassPoint.south: '24 m south',
            CompassPoint.southWest: '24 m south-west',
            CompassPoint.west: '24 m west',
            CompassPoint.northWest: '24 m north-west',
          },
        ),
        (
          'fr',
          {
            CompassPoint.north: 'À 24 m au nord',
            CompassPoint.northEast: 'À 24 m au nord-est',
            CompassPoint.east: 'À 24 m à l’est',
            CompassPoint.southEast: 'À 24 m au sud-est',
            CompassPoint.south: 'À 24 m au sud',
            CompassPoint.southWest: 'À 24 m au sud-ouest',
            CompassPoint.west: 'À 24 m à l’ouest',
            CompassPoint.northWest: 'À 24 m au nord-ouest',
          },
        ),
      ]) {
        final l10n = lookupAppLocalizations(Locale(language));

        for (final point in CompassPoint.values) {
          expect(
            l10n.surroundingsWhere(point.name, '24', '1', '2'),
            equals('${words[point]}, x 1, y 2'),
          );
        }
      }
    });

    testWidgets('says that nothing is in sight, and that a friend stands '
        'right here', (tester) async {
      await open(tester, stateOf(units: [ownUnit('u-2')]));

      expect(find.text('No enemy in sight'), findsOneWidget);
      expect(find.text('No relic in sight'), findsOneWidget);
      expect(
        find.text('Right here, x 100, y 100, HP 100 of 100'),
        findsOneWidget,
      );
    });

    testWidgets('decision 236 says a unit is on its way until it arrives', (
      tester,
    ) async {
      UnitView moving(String id, Duration until) {
        final unit = redUnit(id);
        return UnitView(
          unitId: id,
          unitType: unit.unitType,
          sectionId: unit.sectionId,
          team: unit.team,
          hp: unit.hp,
          maxHp: unit.maxHp,
          position: unit.position,
          movingUntil: until,
        );
      }

      await open(
        tester,
        stateOf(
          units: [
            moving('r-moving', unitsNow + const Duration(seconds: 1)),
            moving('r-there', unitsNow),
          ],
        ),
      );

      final line = find.textContaining(tester.l10n.surroundingsMoving);
      expect(line, findsOneWidget);
      expect(
        find.ancestor(
          of: find.textContaining(named('r-moving')),
          matching: find.ancestor(of: line, matching: find.byType(ListTile)),
        ),
        findsOneWidget,
      );
    });

    testWidgets('is read by a screen reader: headings to jump to, and one '
        'button a line', (tester) async {
      final handle = tester.ensureSemantics();
      await open(tester, stateOf(units: [redUnit('r-1')]));

      for (final heading in [
        'Enemies in sight: 1',
        'No relic in sight',
        tester.l10n.surroundingsPlace,
        'No friend in sight',
      ]) {
        expect(
          tester.getSemantics(find.text(heading)),
          isSemantics(label: heading, isHeader: true),
        );
      }
      expect(
        tester.getSemantics(find.byType(ListTile)),
        isSemantics(
          label:
              'Enemy ${named('r-1')}, team red\n'
              '20 m east, x 120, y 100, HP 100 of 100',
          isButton: true,
          hasTapAction: true,
        ),
      );
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
      handle.dispose();
    });

    testWidgets('fits a phone held sideways, and scrolls', (tester) async {
      await open(
        tester,
        stateOf(
          units: [
            for (var i = 0; i < 20; i++) redUnit('r-$i', x: 140.0 + i),
            ownUnit('u-last', x: 130),
          ],
        ),
        size: const Size(740, 360),
      );
      final last = find.text(named('u-last'));

      await tester.ensureVisible(last);
      await tester.pumpAndSettle();
      await tester.tap(last);
      await tester.pumpAndSettle();

      verify(
        () => battle.add(
          BattlePlaceMenuOpened(
            Position.metres(130, 100, 0),
            unitAt: ownUnit('u-last', x: 130),
          ),
        ),
      ).called(1);
    });

    testWidgets('fits a small phone with the text at twice its size, the '
        'errors of the fields shown', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await open(
        tester,
        stateOf(units: [redUnit('r-1')], relics: [relicAt(40, 100)]),
        size: const Size(360, 640),
      );
      final button = find.text(tester.l10n.placeMenuLabel);

      await tester.ensureVisible(button);
      await tester.pumpAndSettle();
      await tester.tap(button);
      await tester.pumpAndSettle();

      final wrong = find.text(tester.l10n.surroundingsOutside('x', 999));
      expect(wrong, findsOneWidget);
      expect(
        tester.renderObject<RenderParagraph>(wrong).didExceedMaxLines,
        isFalse,
      );
    });

    testWidgets('a relic chosen opens the actions at the relic', (
      tester,
    ) async {
      final relic = relicAt(40, 100);
      await open(tester, stateOf(relics: [relic]));

      await tester.tap(find.text('Relic 1'));
      await tester.pumpAndSettle();

      verify(
        () => battle.add(BattlePlaceMenuOpened(relic.position, relicAt: relic)),
      ).called(1);
      expect(find.byType(SurroundingsDialog), findsNothing);
    });

    testWidgets('coordinates typed open the actions there, on the ground', (
      tester,
    ) async {
      await open(tester, stateOf());
      final l10n = tester.l10n;

      await tester.enterText(
        find.widgetWithText(TextFormField, l10n.surroundingsX),
        '250',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, l10n.surroundingsY),
        '310',
      );
      await tester.tap(find.text(l10n.placeMenuLabel));
      await tester.pumpAndSettle();

      final ground = TerrainSurface(map).heightAt(250, 310);
      verify(
        () => battle.add(
          BattlePlaceMenuOpened(Position.metres(250, 310, ground)),
        ),
      ).called(1);
    });

    testWidgets('the coordinates of something listed open the actions on it', (
      tester,
    ) async {
      final red = redUnit('r-1', x: 120.3);
      final relic = relicAt(119.8, 100);
      await open(tester, stateOf(units: [red], relics: [relic]));
      final l10n = tester.l10n;

      await tester.enterText(
        find.widgetWithText(TextFormField, l10n.surroundingsX),
        '120',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, l10n.surroundingsY),
        '100',
      );
      await tester.tap(find.text(l10n.placeMenuLabel));
      await tester.pumpAndSettle();

      final opened =
          verify(() => battle.add(captureAny())).captured.single
              as BattlePlaceMenuOpened;
      expect(opened.enemyAt, equals(red));
      expect(opened.relicAt, equals(relic));
    });

    testWidgets('of two enemies at the same place, the one chosen is the one '
        'aimed at', (tester) async {
      await open(tester, stateOf(units: [redUnit('r-1'), redUnit('r-2')]));

      await tester.tap(find.textContaining(named('r-2')));
      await tester.pumpAndSettle();

      verify(
        () => battle.add(
          BattlePlaceMenuOpened(
            Position.metres(120, 100, 0),
            enemyAt: redUnit('r-2'),
          ),
        ),
      ).called(1);
    });

    testWidgets('closed, it orders nothing', (tester) async {
      await open(tester, stateOf(units: [redUnit('r-1')]));

      await tester.tap(find.text(tester.l10n.surroundingsClose));
      await tester.pumpAndSettle();

      expect(find.byType(SurroundingsDialog), findsNothing);
      verifyNever(() => battle.add(any()));
    });

    testWidgets('follows the battle while it is open: an enemy comes near, '
        'the host is lost and comes back, then the unit is lost', (
      tester,
    ) async {
      final states = StreamController<BattleState>();
      addTearDown(states.close);
      await open(tester, stateOf(), then: states.stream);
      expect(find.text('No enemy in sight'), findsOneWidget);

      states.add(stateOf(units: [redUnit('r-1')]));
      await tester.pumpAndSettle();
      expect(find.text('Enemies in sight: 1'), findsOneWidget);

      states.add(stateOf().copyWith(status: BattleStatus.lost));
      await tester.pumpAndSettle();
      final lost = tester.l10n.battleStatus(BattleStatus.lost.name);
      expect(find.text(lost), findsOneWidget);
      expect(find.text('Enemies in sight: 1'), findsNothing);

      states.add(stateOf());
      await tester.pumpAndSettle();
      expect(find.text(lost), findsNothing);

      states.add(stateOf(selected: null));
      await tester.pumpAndSettle();
      expect(find.text(tester.l10n.surroundingsGone), findsOneWidget);
      expect(find.byType(PlaceForm), findsNothing);
    });

    testWidgets('keeps the coordinates being typed when the lists above and '
        'below them change', (tester) async {
      final states = StreamController<BattleState>();
      addTearDown(states.close);
      await open(tester, stateOf(), then: states.stream);
      final x = find.widgetWithText(TextFormField, tester.l10n.surroundingsX);
      await tester.enterText(x, '12');

      states.add(stateOf(units: [redUnit('r-1'), ownUnit('u-2', x: 130)]));
      await tester.pumpAndSettle();

      expect(find.byType(ListTile), findsNWidgets(2));
      expect(find.text('12'), findsOneWidget);
      expect(
        tester.widget<EditableText>(find.text('12')).focusNode.hasFocus,
        isTrue,
      );
    });

    testWidgets('decision 270 a unit the player does not order has no list', (
      tester,
    ) async {
      await open(
        tester,
        stateOf(
          selected: 'm-1',
          units: [
            ownUnit('m-1', sectionId: 's-green'),
            redUnit('r-1'),
          ],
        ),
      );

      expect(find.text(tester.l10n.surroundingsGone), findsOneWidget);
      expect(find.byType(ListTile), findsNothing);
    });
  });
}
