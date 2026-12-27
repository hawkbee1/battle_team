import 'package:battle_protocol/battle_protocol.dart';
import 'package:battle_team/battle/battle.dart';
import 'package:battle_team/battle/orders/aim_overlay.dart';
import 'package:battle_team/battle/orders/place_menu.dart';
import 'package:battle_team/battle/orders/unit_action.dart';
import 'package:battle_team/battle/widgets/order_preview.dart';
import 'package:battle_team/names/names.dart';
import 'package:bloc_test/bloc_test.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';

import '../../helpers/fake_host.dart';
import '../../helpers/helpers.dart';

/// Blue's rifleman aiming [action], with [targets] the valid ones.
BattleState _aiming(UnitAction action, List<AimTarget> targets) => BattleState(
  status: BattleStatus.playing,
  units: const {'u-1': blueRifleman, 'r-1': redSoldier},
  relics: const [RelicView(relicId: 'relic-1', position: Position(1, 1, 0))],
  team: 'blue',
  sectionId: 's-blue',
  selectedId: 'u-1',
  aiming: action,
  aimOverlay: AimOverlay(
    action: action,
    center: blueRifleman.position!,
    targets: targets,
  ),
);

void main() {
  group(AimBanner, () {
    setUpAll(registerBattleFallbackValues);

    late MockBattleBloc battle;

    setUp(() => battle = MockBattleBloc());

    Future<void> pump(WidgetTester tester, BattleState state) {
      whenListen(
        battle,
        const Stream<BattleState>.empty(),
        initialState: state,
      );
      return tester.pumpApp(
        MultiBlocProvider(
          providers: [
            BlocProvider<BattleBloc>.value(value: battle),
            BlocProvider<NamesCubit>.value(value: namesCubit()),
          ],
          child: const Scaffold(body: AimBanner(cancelKey: 'Esc')),
        ),
      );
    }

    testWidgets('lists the enemies a shot can aim at, and a tap aims at one', (
      tester,
    ) async {
      await pump(
        tester,
        _aiming(UnitAction.fire, [AimTarget('r-1', redSoldier.position!)]),
      );
      final label = unitLabel(tester.l10n, const BattleNames(), redSoldier);

      expect(find.text(tester.l10n.battleAimTargets), findsOneWidget);
      await tester.tap(find.widgetWithText(TextButton, label));

      verify(() => battle.add(const BattleAimed(AimPoint(unitId: 'r-1'))))
          .called(1);
    });

    testWidgets('WCAG 2.1.1 a keyboard aims at a target with Enter', (
      tester,
    ) async {
      await pump(
        tester,
        _aiming(UnitAction.fire, [AimTarget('r-1', redSoldier.position!)]),
      );
      final label = unitLabel(tester.l10n, const BattleNames(), redSoldier);

      Focus.of(tester.element(find.text(label))).requestFocus();
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);

      verify(() => battle.add(const BattleAimed(AimPoint(unitId: 'r-1'))))
          .called(1);
    });

    testWidgets('lists the relics a capture can aim at, by their name', (
      tester,
    ) async {
      await pump(
        tester,
        _aiming(UnitAction.capture, [
          const AimTarget('relic-1', Position(1, 1, 0)),
        ]),
      );

      await tester.tap(find.widgetWithText(TextButton, 'relic-1'));

      verify(() => battle.add(const BattleAimed(AimPoint(relicId: 'relic-1'))))
          .called(1);
    });

    testWidgets('lists nothing for an action aimed at a place', (tester) async {
      await pump(tester, _aiming(UnitAction.pound, const []));

      expect(find.text(tester.l10n.battleAimTargets), findsNothing);
      expect(find.byType(TextButton), findsNothing);
    });
  });
}
