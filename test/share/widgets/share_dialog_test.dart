import 'package:battle_client/battle_client.dart';
import 'package:battle_protocol/battle_protocol.dart';
import 'package:battle_team/names/names.dart';
import 'package:battle_team/share/bloc/share_bloc.dart';
import 'package:battle_team/share/widgets/share_dialog.dart';
import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';

import '../../helpers/fake_host.dart';
import '../../helpers/helpers.dart';

const _receiver = UnitView(
  unitId: 'c-green',
  unitType: 'commander',
  sectionId: 's-green',
  team: 'blue',
  hp: 200,
  maxHp: 200,
  position: Position(50800, 5500, 3000),
  level: 1,
);

/// A blue unit [id] of [level].
UnitView _own(String id, {int level = 1}) => UnitView(
  unitId: id,
  unitType: 'soldier',
  sectionId: 's-blue',
  team: 'blue',
  hp: 100,
  maxHp: 100,
  level: level,
  private: blueRifleman.private,
);

const _names = BattleNames({
  's-green': SectionNames(units: {'c-green': 'Alix'}),
  's-blue': SectionNames(units: {'u-1': 'Bo', 'u-2': 'Cy'}),
});

ShareState _state({
  ShareNotice? notice,
  ShareAmount amount = const ShareAmount.pure(),
}) => ShareState(
  sharing: const RosterSharing(radiusM: 10, unitFeePerLevel: 10),
  section: const SectionPrivate(money: 500, xp: 0),
  units: {
    'c-green': _receiver,
    'u-1': _own('u-1', level: 2),
    'u-2': _own('u-2'),
  },
  sectionId: 's-blue',
  receiverId: 'c-green',
  notice: notice,
  unitChecks: const {
    'u-1': PreCheckPassed(),
    'u-2': PreCheckRefused(PreCheckRefusal.notSendable),
  },
  fees: const {'u-1': 20, 'u-2': 10},
  amount: amount,
);

void main() {
  group(ShareDialog, () {
    late MockShareBloc share;

    setUp(() {
      share = MockShareBloc();
    });

    Future<void> pump(WidgetTester tester, ShareState state) {
      whenListen(share, const Stream<ShareState>.empty(), initialState: state);
      return tester.pumpApp(
        MultiBlocProvider(
          providers: [
            BlocProvider<ShareBloc>.value(value: share),
            BlocProvider<NamesCubit>.value(value: namesCubit(_names)),
          ],
          child: const ShareDialog(),
        ),
      );
    }

    testWidgets('names the receiver, the money and each unit with its fee', (
      tester,
    ) async {
      await pump(tester, _state());

      final l10n = tester.l10n;
      expect(
        find.text(l10n.shareTitle('Alix (${l10n.unitTypeName('commander')})')),
        findsOneWidget,
      );
      expect(find.text(l10n.shopMoney(500)), findsOneWidget);
      expect(find.text(l10n.shareUnitFee(2, 20)), findsOneWidget);
      expect(find.text(l10n.battleRefusal('not_sendable')), findsOneWidget);
    });

    testWidgets('ECO-23 a unit the client expects to go is sent with a tap', (
      tester,
    ) async {
      await pump(tester, _state());

      final sends = find.widgetWithText(TextButton, tester.l10n.shareSend);
      await tester.tap(sends.first);

      verify(() => share.add(const ShareUnitSendRequested('u-1'))).called(1);
      expect(tester.widget<TextButton>(sends.last).onPressed, isNull);
    });

    testWidgets('ECO-08 tells the cubit the amount typed', (tester) async {
      await pump(tester, _state());

      await tester.enterText(find.byType(TextField), '120');

      verify(() => share.add(const ShareAmountChanged('120'))).called(1);
    });

    testWidgets('ECO-08 sends a valid amount', (tester) async {
      await pump(tester, _state(amount: const ShareAmount.dirty('120')));

      await tester.tap(
        find.widgetWithText(FilledButton, tester.l10n.shareSend),
      );

      verify(() => share.add(const ShareMoneySendRequested())).called(1);
    });

    testWidgets('sends no amount that is not valid, and says why', (
      tester,
    ) async {
      await pump(tester, _state(amount: const ShareAmount.dirty('0')));

      final send = find.widgetWithText(FilledButton, tester.l10n.shareSend);
      expect(tester.widget<FilledButton>(send).onPressed, isNull);
      expect(find.text(tester.l10n.shareAmountInvalid), findsOneWidget);
    });

    testWidgets('sends nothing before an amount is typed, and says nothing', (
      tester,
    ) async {
      await pump(tester, _state());

      final send = find.widgetWithText(FilledButton, tester.l10n.shareSend);
      expect(tester.widget<FilledButton>(send).onPressed, isNull);
      expect(find.text(tester.l10n.shareAmountInvalid), findsNothing);
    });

    testWidgets("shows the host's answer", (tester) async {
      await pump(
        tester,
        _state(
          notice: const ShareNotice(
            order: 'send_unit',
            item: 'u-1',
            refusal: 'no_room',
          ),
        ),
      );

      expect(find.text(tester.l10n.battleRefusal('no_room')), findsOneWidget);
    });

    testWidgets('says so when the host accepted', (tester) async {
      await pump(
        tester,
        _state(
          notice: const ShareNotice(order: 'send_unit', item: 'u-1'),
        ),
      );

      expect(find.text(tester.l10n.shareSent), findsOneWidget);
    });

    testWidgets('closes', (tester) async {
      await tester.pumpApp(
        Builder(
          builder: (context) => TextButton(
            onPressed: () => showDialog<void>(
              context: context,
              builder: (_) => MultiBlocProvider(
                providers: [
                  BlocProvider<ShareBloc>.value(value: share),
                  BlocProvider<NamesCubit>.value(value: namesCubit(_names)),
                ],
                child: const ShareDialog(),
              ),
            ),
            child: const Text('open'),
          ),
        ),
      );
      whenListen(
        share,
        const Stream<ShareState>.empty(),
        initialState: _state(),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();

      await tester.tap(find.text(tester.l10n.placeMenuClose));
      await tester.pumpAndSettle();

      expect(find.byType(ShareDialog), findsNothing);
    });
  });
}
