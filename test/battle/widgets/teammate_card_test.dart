import 'package:battle_protocol/battle_protocol.dart';
import 'package:battle_team/battle/battle.dart';
import 'package:battle_team/battle/widgets/teammate_card.dart';
import 'package:battle_team/names/names.dart';
import 'package:battle_team/share/bloc/share_bloc.dart';
import 'package:battle_team/share/widgets/share_dialog.dart';
import 'package:battle_team/unit_stats/view/unit_stats_sheet.dart';
import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';

import '../../helpers/helpers.dart';

const _green = UnitView(
  unitId: 'c-green',
  unitType: 'commander',
  sectionId: 's-green',
  team: 'blue',
  hp: 200,
  maxHp: 200,
  position: Position(50800, 5500, 3000),
  level: 4,
);

const _names = BattleNames({
  's-green': SectionNames(name: 'Green Owls', units: {'c-green': 'Alix'}),
});

void main() {
  group(TeammateCard, () {
    late MockBattleBloc battle;
    late MockShareBloc share;

    setUp(() {
      battle = MockBattleBloc();
      share = MockShareBloc();
      when(() => share.state).thenReturn(const ShareState());
    });

    Future<void> pump(WidgetTester tester, {String? shareWith}) {
      whenListen(
        battle,
        const Stream<BattleState>.empty(),
        initialState: BattleState(
          team: 'blue',
          sectionId: 's-blue',
          units: const {'c-green': _green},
          selectedId: 'c-green',
          shareWith: shareWith,
        ),
      );
      return tester.pumpApp(
        MultiBlocProvider(
          providers: [
            BlocProvider<BattleBloc>.value(value: battle),
            BlocProvider<ShareBloc>.value(value: share),
            BlocProvider<NamesCubit>.value(value: namesCubit(_names)),
          ],
          child: RepositoryProvider.value(
            value: testUnitStats(),
            child: const Scaffold(body: TeammateCard(unit: _green)),
          ),
        ),
      );
    }

    testWidgets("shows the teammate's unit, its section and its level", (
      tester,
    ) async {
      await pump(tester);

      final l10n = tester.l10n;
      expect(
        find.text('Alix (${l10n.unitTypeName('commander')})'),
        findsOneWidget,
      );
      expect(find.text(l10n.teammateSection('Green Owls')), findsOneWidget);
      expect(find.text(l10n.activeUnitLevel(4)), findsOneWidget);
      expect(find.text(l10n.shareOpen), findsNothing);
    });

    testWidgets('a commander within reach has a Share button that opens the '
        'share menu toward him', (tester) async {
      await pump(tester, shareWith: 'c-green');

      await tester.tap(find.text(tester.l10n.shareOpen));
      await tester.pumpAndSettle();

      verify(() => share.add(const ShareOpened('c-green'))).called(1);
      expect(find.byType(ShareDialog), findsOneWidget);
    });

    testWidgets("decision 237 a tap on the teammate's name opens its type's "
        'stats and its level, none of its HP', (tester) async {
      await pump(tester);

      final l10n = tester.l10n;
      await tester.tap(find.text('Alix (${l10n.unitTypeName('commander')})'));
      await tester.pumpAndSettle();

      final sheet = find.byType(UnitStatsSheet);
      expect(
        find.descendant(of: sheet, matching: find.text('Alix')),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: sheet,
          matching: find.text(l10n.activeUnitLevel(4)),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: sheet,
          matching: find.text(l10n.unitStatsOutOf('200', '200')),
        ),
        findsNothing,
      );
      expect(
        find.descendant(of: sheet, matching: find.text(l10n.unitStatsThisUnit)),
        findsNothing,
      );
    });
  });
}
