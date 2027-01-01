import 'package:battle_protocol/battle_protocol.dart';
import 'package:battle_team/unit_stats/model/unit_type_stats.dart';
import 'package:battle_team/unit_stats/view/unit_name_button.dart';
import 'package:battle_team/unit_stats/view/unit_stats_sheet.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/helpers.dart';

/// A soldier of the section whose values are its type's: sight 30 m.
const _plain = UnitView(
  unitId: 'u-2',
  unitType: 'soldier',
  sectionId: 's-blue',
  team: 'blue',
  hp: 80,
  maxHp: 100,
  position: Position(10000, 10000, 0),
  weapon: 'machine_gun',
  level: 2,
  private: UnitPrivate(
    sightRangeM: 30,
    place: UnitPlace.deployed,
    ap: ApView(value: 12, at: unitsNow, perHour: 2, max: 30),
    morale: 50,
    rounds: 7,
    xpEarned: 40,
    xpUnspent: 0,
  ),
);

/// A teammate's soldier: no private state (decision 237).
const _mate = UnitView(
  unitId: 'm-1',
  unitType: 'soldier',
  sectionId: 's-green',
  team: 'blue',
  hp: 60,
  maxHp: 100,
  position: Position(10000, 10000, 0),
  level: 5,
);

void main() {
  group('the unit stats sheet', () {
    late UnitStatsBook book;

    setUpAll(() => book = testUnitStats());

    group(UnitStatsSheet, () {
      Future<void> pump(
        WidgetTester tester,
        UnitView unit, {
        String? type,
        Locale? locale,
      }) => tester.pumpApp(
        Scaffold(
          body: UnitStatsSheet(
            unit: unit,
            name: 'Alix',
            type: book.of(type ?? unit.unitType),
          ),
        ),
        locale: locale,
      );

      testWidgets('UNIT-45 an own unit with a skill shows its value beside its '
          "type's", (tester) async {
        // ownUnit sees 60 m; the soldier's type, 30 m.
        await pump(tester, ownUnit('u-1'));

        final l10n = tester.l10n;
        expect(find.text('Alix'), findsOneWidget);
        expect(find.text(l10n.unitTypeName('soldier')), findsOneWidget);
        expect(find.text(l10n.activeUnitLevel(1)), findsOneWidget);
        expect(find.text(l10n.activeUnitXp('0')), findsOneWidget);
        expect(find.text(l10n.unitStatsThisUnit), findsOneWidget);
        expect(find.text(l10n.unitStatsItsType), findsOneWidget);
        expect(find.text(l10n.unitStatsMetres('60')), findsOneWidget);
        expect(find.text(l10n.unitStatsOutOf('100', '100')), findsOneWidget);
        expect(find.text(l10n.unitStatsApPerHour('1')), findsOneWidget);
        // The type's values: hit points and AP maximum, sight, camouflage.
        expect(find.text('100'), findsOneWidget);
        expect(find.text('30'), findsNWidgets(2));
        expect(find.text(l10n.unitStatsMetres('30')), findsOneWidget);
        expect(find.text(l10n.unitStatsMetres('10')), findsOneWidget);
        expect(find.text(l10n.unitStatsMetresPerSecond('5')), findsOneWidget);
        expect(find.text(l10n.unitStatsApPerMetreValue('1')), findsOneWidget);
        expect(find.text('1'), findsOneWidget);
      });

      testWidgets("M7.33 an own unit whose values are its type's shows one "
          'column, its weapon in its slot and its rounds', (tester) async {
        await pump(tester, _plain);

        final l10n = tester.l10n;
        expect(find.text(l10n.unitStatsThisUnit), findsNothing);
        expect(find.text(l10n.unitStatsOutOf('80', '100')), findsOneWidget);
        expect(find.text('30'), findsOneWidget);
        expect(find.text(l10n.unitStatsApPerHour('2')), findsOneWidget);
        expect(find.text(l10n.unitStatsMetres('30')), findsOneWidget);
        expect(find.text(l10n.activeUnitXp('40')), findsOneWidget);
        expect(
          find.text(
            '${l10n.battleWeapon('machine_gun')} · ${l10n.unitStatsInSlot}',
          ),
          findsOneWidget,
        );
        expect(
          find.text('${l10n.battleWeapon('rifle')} · ${l10n.unitStatsDefault}'),
          findsOneWidget,
        );
        expect(find.text(l10n.battleRounds('7', '100')), findsOneWidget);
      });

      testWidgets(
        'M7.33 lists every weapon of the type with its range, damage, '
        'AP a shot and magazine',
        (tester) async {
          await pump(tester, _plain);

          final l10n = tester.l10n;
          expect(find.text(l10n.unitStatsWeapons), findsOneWidget);
          for (final weapon in book.of('soldier')!.weapons) {
            expect(
              find.text(
                l10n.unitStatsWeapon(
                  weapon.rangeM.toStringAsFixed(0),
                  weapon.damage.toStringAsFixed(0),
                  weapon.apPerShot.toStringAsFixed(0),
                  weapon.magazine,
                ),
              ),
              findsOneWidget,
            );
          }
        },
      );

      testWidgets("decision 237 a teammate's unit shows its level and its "
          "type's values, no HP nor AP of its own", (tester) async {
        await pump(tester, _mate);

        final l10n = tester.l10n;
        expect(find.text(l10n.activeUnitLevel(5)), findsOneWidget);
        expect(find.text(l10n.unitStatsThisUnit), findsNothing);
        expect(find.text(l10n.unitStatsOutOf('60', '100')), findsNothing);
        expect(find.text(l10n.unitStatsApRecovery), findsNothing);
        expect(find.textContaining('XP'), findsNothing);
        expect(find.text(l10n.unitStatsInSlot), findsNothing);
        expect(find.text(l10n.unitStatsHp), findsOneWidget);
        expect(find.text('100'), findsOneWidget);
        expect(find.text(l10n.unitStatsMetres('30')), findsOneWidget);
        expect(
          find.text('${l10n.battleWeapon('rifle')} · ${l10n.unitStatsDefault}'),
          findsOneWidget,
        );
      });

      testWidgets('M7.33 the HQ has no buy level and no weapon', (
        tester,
      ) async {
        await pump(tester, hqUnit('blue'));

        final l10n = tester.l10n;
        expect(find.text(l10n.unitStatsBuyLevel), findsNothing);
        expect(find.text(l10n.battleNoWeapon), findsOneWidget);
      });

      testWidgets("M7.33 a type the plan does not have shows the unit's values "
          'and says so', (tester) async {
        await pump(tester, ownUnit('u-1'), type: 'no_such_unit');

        final l10n = tester.l10n;
        expect(find.text(l10n.unitStatsUnknownType), findsOneWidget);
        expect(find.text(l10n.unitStatsMetres('60')), findsOneWidget);
        expect(find.text(l10n.unitStatsSpeed), findsNothing);
        expect(find.text(l10n.battleNoWeapon), findsOneWidget);
      });

      testWidgets('M7.33 a teammate of a type the plan does not have shows '
          'no value', (tester) async {
        await pump(tester, _mate, type: 'no_such_unit');

        final l10n = tester.l10n;
        expect(find.text(l10n.unitStatsUnknownType), findsOneWidget);
        expect(find.text(l10n.unitStatsHp), findsNothing);
        expect(find.text(l10n.unitStatsSight), findsNothing);
      });

      testWidgets('its values copy as the table reads', (tester) async {
        final copied = captureClipboard(tester);
        await pump(tester, _plain);
        await tester.pumpAndSettle();
        final l10n = tester.l10n;

        await tester.dragSelect(
          find.text('Alix'),
          find.text(l10n.unitStatsOutOf('80', '100')),
        );
        await tester.sendShortcut(LogicalKeyboardKey.keyC);

        expect(
          copied(),
          equals(
            'Alix\n'
            '${l10n.unitTypeName('soldier')}\n'
            '${l10n.activeUnitLevel(2)}\n'
            '${l10n.activeUnitXp('40')}\n'
            '${l10n.unitStatsHp} · ${l10n.unitStatsOutOf('80', '100')}',
          ),
        );
      });

      testWidgets('M7.33 speaks French', (tester) async {
        await pump(tester, ownUnit('u-1'), locale: const Locale('fr'));

        expect(find.text('Cette unité'), findsOneWidget);
        expect(find.text('Son type'), findsOneWidget);
        expect(find.text('Points de vie'), findsOneWidget);
        expect(find.text('1 PA/h'), findsOneWidget);
        expect(
          find.text('Portée 30 m · dégâts 12 · 5 PA par tir · 10 cartouches'),
          findsOneWidget,
        );
      });
    });

    group(UnitNameButton, () {
      Future<void> pump(WidgetTester tester, Size size) async {
        tester.view
          ..physicalSize = size
          ..devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await tester.pumpApp(
          RepositoryProvider.value(
            value: book,
            child: Scaffold(
              body: UnitNameButton(
                unit: ownUnit('u-1'),
                name: 'Alix',
                label: 'Alix (Soldier)',
              ),
            ),
          ),
        );
      }

      Future<void> open(WidgetTester tester) async {
        await tester.tap(find.text('Alix (Soldier)'));
        await tester.pumpAndSettle();
      }

      testWidgets('M7.33 its tooltip says it opens the stats', (tester) async {
        await pump(tester, const Size(1200, 800));

        expect(
          find.byTooltip(tester.l10n.unitStatsOpen('Alix')),
          findsOneWidget,
        );
      });

      testWidgets('M7.33 opens the stats in a dialog on a desktop, which the '
          'close button closes', (tester) async {
        await pump(tester, const Size(1200, 800));
        await open(tester);

        expect(find.byType(Dialog), findsOneWidget);
        expect(find.byType(UnitStatsSheet), findsOneWidget);

        await tester.tap(find.byType(CloseButton));
        await tester.pumpAndSettle();
        expect(find.byType(UnitStatsSheet), findsNothing);
      });

      testWidgets('a click on the close button that moves a little closes the '
          'dialog', (tester) async {
        await pump(tester, const Size(1200, 800));
        await open(tester);

        final click = await tester.startGesture(
          tester.getCenter(find.byType(CloseButton)),
          kind: PointerDeviceKind.mouse,
        );
        await tester.pump();
        await click.moveBy(const Offset(-5, 0));
        await click.up();
        await tester.pumpAndSettle();

        expect(find.byType(UnitStatsSheet), findsNothing);
      });

      testWidgets('M7.33 Escape closes the dialog', (tester) async {
        await pump(tester, const Size(1200, 800));
        await open(tester);

        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await tester.pumpAndSettle();
        expect(find.byType(UnitStatsSheet), findsNothing);
      });

      testWidgets('M7.33 a tap outside closes the dialog', (tester) async {
        await pump(tester, const Size(1200, 800));
        await open(tester);

        await tester.tapAt(const Offset(5, 5));
        await tester.pumpAndSettle();
        expect(find.byType(UnitStatsSheet), findsNothing);
      });

      testWidgets('M7.33 opens the stats in a bottom sheet on a phone, which a '
          'tap outside closes', (tester) async {
        await pump(tester, const Size(400, 800));
        await open(tester);

        expect(find.byType(BottomSheet), findsOneWidget);
        expect(find.byType(Dialog), findsNothing);
        expect(find.byType(UnitStatsSheet), findsOneWidget);

        await tester.tapAt(const Offset(5, 5));
        await tester.pumpAndSettle();
        expect(find.byType(UnitStatsSheet), findsNothing);
      });

      testWidgets('M7.33 the close button closes the bottom sheet', (
        tester,
      ) async {
        await pump(tester, const Size(400, 800));
        await open(tester);

        await tester.tap(find.byType(CloseButton));
        await tester.pumpAndSettle();
        expect(find.byType(UnitStatsSheet), findsNothing);
      });
    });
  });
}
