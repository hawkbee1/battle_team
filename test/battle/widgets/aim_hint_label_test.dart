import 'package:battle_team/battle/battle.dart';
import 'package:battle_team/battle/orders/aim_hint.dart';
import 'package:battle_team/battle/widgets/aim_hint_label.dart';
import 'package:battle_team/l10n/l10n.dart';
import 'package:battle_team/names/names.dart';
import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';

import '../../helpers/fake_host.dart';
import '../../helpers/l10n.dart';
import '../../helpers/names.dart';

class _MockBattleCubit extends MockCubit<BattleState> implements BattleCubit;

void main() {
  group(AimHintLabel, () {
    late BattleCubit cubit;

    setUp(() {
      cubit = _MockBattleCubit();
      when(() => cubit.state).thenReturn(
        const BattleState(
          status: BattleStatus.playing,
          units: {'hq-blue': blueHq},
          team: 'blue',
          sectionId: 's-blue',
        ),
      );
    });

    Future<void> pump(WidgetTester tester, AimHint hint) => tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: appLocalizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: MultiBlocProvider(
            providers: [
              BlocProvider<BattleCubit>.value(value: cubit),
              BlocProvider<NamesCubit>.value(value: namesCubit()),
            ],
            child: AimHintLabel(hint: hint),
          ),
        ),
      ),
    );

    testWidgets('names a target of the view by its label: the HQ by its '
        'type alone (Q-HQ-19)', (tester) async {
      await pump(
        tester,
        const AimHint(costAp: 1, targetId: 'hq-blue', targetType: 'hq'),
      );

      expect(
        find.text(
          '${tester.l10n.unitTypeName('hq')} · '
          '${tester.l10n.placeMenuCost('1')}',
        ),
        findsOneWidget,
      );
    });

    testWidgets('names a target that left the view by the type the hint '
        'kept', (tester) async {
      await pump(tester, const AimHint(targetId: 'r-1', targetType: 'soldier'));

      expect(find.text(tester.l10n.unitTypeName('soldier')), findsOneWidget);
    });
  });
}
