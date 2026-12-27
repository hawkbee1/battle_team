import 'package:battle_client/battle_client.dart';
import 'package:battle_protocol/battle_protocol.dart';
import 'package:battle_team/battle/battle.dart';
import 'package:battle_team/battle/widgets/weapon_panel.dart';
import 'package:battle_team/clock/bloc/battle_clock_bloc.dart';
import 'package:battle_team/l10n/l10n.dart';
import 'package:battle_team/names/names.dart';
import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';

import '../../helpers/clock.dart';
import '../../helpers/fake_host.dart';
import '../../helpers/l10n.dart';
import '../../helpers/names.dart';

class _MockBattleBloc extends MockCubit<BattleState> implements BattleBloc;

const _passed = PreCheckPassed();
const _now = Duration(hours: 1);

/// The rifleman, busy until [busyUntil].
UnitView _busy(Duration busyUntil) => UnitView(
  unitId: 'u-1',
  unitType: 'soldier',
  sectionId: 's-blue',
  team: 'blue',
  hp: 100,
  maxHp: 100,
  position: blueRifleman.position,
  weapon: 'rifle',
  private: UnitPrivate(
    sightRangeM: 60,
    place: UnitPlace.deployed,
    ap: blueRifleman.private!.ap,
    morale: 100,
    rounds: 4,
    xpEarned: 0,
    xpUnspent: 0,
    busyUntil: busyUntil,
  ),
);

void main() {
  group('the weapon panel', () {
    setUpAll(() => registerFallbackValue(blueRifleman));

    group(WeaponPanel, () {
      late _MockBattleBloc cubit;

      /// The cubit's state: the selected rifleman, its magazine of [magazine]
      /// rounds and the [swaps] it may make.
      void given({
        int? magazine = 10,
        Map<String, PreChecked> swaps = const {},
      }) => when(() => cubit.state).thenReturn(
        BattleState(
          status: BattleStatus.playing,
          units: const {'u-1': blueRifleman, 'r-1': redSoldier},
          team: 'blue',
          sectionId: 's-blue',
          selectedId: 'u-1',
          magazine: magazine,
          swaps: swaps,
        ),
      );

      setUp(() {
        cubit = _MockBattleBloc();
        given();
      });

      Future<void> pump(
        WidgetTester tester, {
        UnitView? unit,
        Locale? locale,
      }) => tester.pumpWidget(
        MaterialApp(
          locale: locale,
          localizationsDelegates: appLocalizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: MultiBlocProvider(
              providers: [
                BlocProvider<BattleBloc>.value(value: cubit),
                BlocProvider<NamesCubit>.value(value: namesCubit()),
                BlocProvider<BattleClockBloc>.value(value: clockAt(_now)),
              ],
              child: WeaponPanel(unit: unit ?? blueRifleman),
            ),
          ),
        ),
      );

      /// Whether the button labelled [label] can be pressed.
      bool enabled(WidgetTester tester, String label) => tester
          .widget<TextButton>(find.widgetWithText(TextButton, label))
          .enabled;

      testWidgets('M7.5 shows the weapon, its rounds and no reload under way', (
        tester,
      ) async {
        await pump(tester);

        expect(find.text('Rifle · Rounds 10/10'), findsOneWidget);
        expect(find.textContaining('Busy'), findsNothing);
      });

      testWidgets('M7.5 shows a weapon busy being reloaded or swapped', (
        tester,
      ) async {
        await pump(tester, unit: _busy(_now + const Duration(seconds: 3)));

        expect(find.text('Rifle · Rounds 4/10 · Busy for 3 s'), findsOneWidget);
      });

      testWidgets('M7.5 shows no busy weapon once its time is up', (
        tester,
      ) async {
        await pump(tester, unit: _busy(_now));

        expect(find.text('Rifle · Rounds 4/10'), findsOneWidget);
      });

      testWidgets('M7.5 shows a magazine it has no size for', (tester) async {
        given(magazine: null);

        await pump(tester);

        expect(find.text('Rifle · Rounds 10/?'), findsOneWidget);
      });

      testWidgets('UNIT-38 a unit with no weapon says so', (tester) async {
        await pump(tester, unit: blueCommander);

        expect(find.text(tester.l10n.battleNoWeapon), findsOneWidget);
        expect(find.textContaining('Rounds'), findsNothing);
      });

      testWidgets('M7.17 no Fire, Reload or Swap button without a spare '
          'weapon: those are actions of the bar', (tester) async {
        await pump(tester);

        expect(find.byType(TextButton), findsNothing);
      });

      testWidgets('COMBAT-28 offers each spare weapon the unit may take', (
        tester,
      ) async {
        given(swaps: {'machine_gun': _passed});

        await pump(tester);
        await tester.tap(
          find.widgetWithText(TextButton, 'Swap to Machine gun'),
        );

        verify(() => cubit.add(const BattleWeaponSwapped('machine_gun')))
            .called(1);
      });

      testWidgets(
        'COMBAT-28 away from the storage place it cannot swap, and says why',
        (tester) async {
          given(
            swaps: {
              'machine_gun': const PreCheckRefused(
                PreCheckRefusal.notAtStorage,
              ),
            },
          );

          await pump(tester);

          expect(enabled(tester, 'Swap to Machine gun'), isFalse);
          expect(find.text('Not next to the storage place'), findsOneWidget);
        },
      );

      testWidgets('M7.5 says everything in French', (tester) async {
        given(swaps: {'machine_gun': _passed});

        await pump(tester, locale: const Locale('fr'));

        expect(find.text('Fusil · Cartouches 10/10'), findsOneWidget);
        expect(
          find.widgetWithText(TextButton, 'Prendre : Mitrailleuse'),
          findsOneWidget,
        );
      });
    });

    group(AimReticle, () {
      testWidgets('COMBAT-14 is a cross in the middle that takes no tap', (
        tester,
      ) async {
        await tester.pumpWidget(
          const MaterialApp(home: Scaffold(body: AimReticle())),
        );

        expect(find.byType(AimReticle), findsOneWidget);
        final centre = tester.getCenter(find.byType(AimReticle));
        expect(centre, tester.getCenter(find.byType(Scaffold)));
        final ignoring = tester.widget<IgnorePointer>(
          find.descendant(
            of: find.byType(AimReticle),
            matching: find.byType(IgnorePointer),
          ),
        );
        expect(ignoring.ignoring, isTrue);
      });
    });
  });
}
