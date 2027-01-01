import 'package:battle_protocol/battle_protocol.dart' show LogReply;
import 'package:battle_rules/battle_rules.dart' show drawnUnitName;
import 'package:battle_stats/battle_stats.dart';
import 'package:battle_team/battle/battle.dart';
import 'package:battle_team/battle_log/battle_log.dart';
import 'package:battle_team/l10n/l10n.dart';
import 'package:battle_team/names/names.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';

import '../../helpers/clipboard.dart';
import '../../helpers/l10n.dart';
import '../../helpers/mocks.dart';
import '../../helpers/names.dart';

/// Blue's log of a battle: its mortar hit by a shooter it never saw, and a
/// red soldier it saw move.
final SectionLog _log = (
  sectionId: 's-blue',
  lines: [
    LogLine(
      at: const Duration(seconds: 30),
      time: DateTime.utc(2026, 12, 1, 9),
      sectionId: 's-blue',
      player: 'Camille',
      unitId: 'mortar-1',
      unitType: 'mortar',
      results: const [
        LogResult('hit_by_unseen', damage: 30, detail: 'damaged'),
      ],
    ),
    const LogLine(
      at: Duration(seconds: 40),
      sectionId: 's-red',
      player: 'Lou',
      unitId: 'soldier-2',
      unitType: 'soldier',
      results: [LogResult('moving', detail: '0:01:00')],
    ),
    const LogLine(
      at: Duration(seconds: 50),
      sectionId: 's-blue',
      player: 'Camille',
      unitId: 'mortar-1',
      unitType: 'mortar',
      action: LogAction('move', target: '10, 20'),
      results: [LogResult('moving', detail: '0:02:00')],
      origin: 'player',
      seq: 3,
    ),
  ],
);

void main() {
  group('the battle log pages', () {
    late MockBattleLogRepository repository;

    setUp(() => repository = MockBattleLogRepository());

    Future<void> pump(
      WidgetTester tester,
      Widget page, {
      Size size = const Size(1200, 800),
      Locale? locale,
      NamesRepository? names,
    }) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      // Above the app, as `App` provides it: the pages pushed reach it.
      await tester.pumpWidget(
        MultiRepositoryProvider(
          providers: [
            RepositoryProvider<BattleLogRepository>.value(value: repository),
            RepositoryProvider<NamesRepository>.value(
              value: names ?? namesRepository(),
            ),
          ],
          child: MaterialApp(
            locale: locale,
            localizationsDelegates: appLocalizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: page,
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    group(BattleLogPage, () {
      testWidgets("M7.18 shows the section's log in five columns on a wide "
          'screen: date and time, section, unit, action, result', (
        tester,
      ) async {
        when(() => repository.read('b-1')).thenAnswer((_) async => _log);

        await pump(tester, const BattleLogPage(battleId: 'b-1'));

        for (final column in [
          'Date and time',
          'Section',
          'Unit',
          'Action',
          'Result',
        ]) {
          expect(find.text(column), findsOneWidget);
        }
        expect(find.text('Camille (you)'), findsNWidgets(2));
        expect(find.text('Lou'), findsOneWidget);
        expect(find.text('Move to 10, 20'), findsOneWidget);
        expect(
          find.text('${drawnUnitName('soldier-2')} (Soldier)'),
          findsOneWidget,
        );
      });

      testWidgets('decision 237 a hit by an unseen shooter shows the hit and '
          'nothing of the shooter', (tester) async {
        when(() => repository.read('b-1')).thenAnswer((_) async => _log);

        await pump(tester, const BattleLogPage(battleId: 'b-1'));

        expect(
          find.text('Hit by an unseen shooter: −30 HP, damaged'),
          findsOneWidget,
        );
        final shown = tester
            .widgetList<Text>(find.byType(Text))
            .map((text) => text.data ?? '')
            .join('\n');
        for (final unseen in ['art-r', 's-red', 'a-red', 'a-blue']) {
          expect(shown, isNot(contains(unseen)));
        }
      });

      testWidgets('M7.18 shows each line as a tile on a phone, in French', (
        tester,
      ) async {
        when(() => repository.read('b-1')).thenAnswer((_) async => _log);

        await pump(
          tester,
          const BattleLogPage(battleId: 'b-1'),
          size: const Size(400, 800),
          locale: const Locale('fr'),
        );

        expect(find.text('Journal de bataille'), findsOneWidget);
        expect(find.text('Date et heure'), findsNothing);
        expect(find.byType(ListTile), findsNWidgets(3));
        expect(
          find.text('0:00:40 — Lou · ${drawnUnitName('soldier-2')} (Soldat)'),
          findsOneWidget,
        );
        expect(find.text('En route, arrive à 0:01:00'), findsOneWidget);
        expect(
          find.text('Aller à 10, 20\nEn route, arrive à 0:02:00'),
          findsOneWidget,
        );
      });

      testWidgets('M7.19 filters the lines by the words typed', (tester) async {
        when(() => repository.read('b-1')).thenAnswer((_) async => _log);
        await pump(tester, const BattleLogPage(battleId: 'b-1'));

        await tester.enterText(find.byType(TextField), 'lou');
        await tester.pumpAndSettle();
        expect(find.text('Lou'), findsOneWidget);
        expect(find.text('Camille (you)'), findsNothing);

        await tester.enterText(find.byType(TextField), 'nothing like it');
        await tester.pumpAndSettle();
        expect(find.text(tester.l10n.battleLogNoMatch), findsOneWidget);
        expect(find.text('Lou'), findsNothing);
      });

      testWidgets('M7.19 orders the lines by a column header, then the other '
          'way round', (tester) async {
        when(() => repository.read('b-1')).thenAnswer((_) async => _log);
        await pump(tester, const BattleLogPage(battleId: 'b-1'));
        const unseen = 'Hit by an unseen shooter: −30 HP, damaged';
        double top(String text) => tester.getTopLeft(find.text(text).first).dy;

        expect(top(unseen), lessThan(top('Move to 10, 20')));
        expect(find.byIcon(Icons.arrow_upward), findsOneWidget);

        await tester.tap(find.text(tester.l10n.battleLogTime));
        await tester.pumpAndSettle();
        expect(find.byIcon(Icons.arrow_downward), findsOneWidget);
        expect(top('Move to 10, 20'), lessThan(top(unseen)));

        await tester.tap(find.text(tester.l10n.battleLogSection));
        await tester.pumpAndSettle();
        expect(find.byIcon(Icons.arrow_upward), findsOneWidget);
        expect(top('Move to 10, 20'), lessThan(top('Lou')));
      });

      testWidgets('M7.19 filters and orders on a phone, in French', (
        tester,
      ) async {
        when(() => repository.read('b-1')).thenAnswer((_) async => _log);
        await pump(
          tester,
          const BattleLogPage(battleId: 'b-1'),
          size: const Size(400, 800),
          locale: const Locale('fr'),
        );

        await tester.enterText(find.byType(TextField), 'camille');
        await tester.pumpAndSettle();
        expect(find.byType(ListTile), findsNWidgets(2));

        await tester.tap(find.byTooltip('Trier par'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Unité').last);
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip('Trier par'));
        await tester.pumpAndSettle();
        expect(find.byIcon(Icons.arrow_upward), findsOneWidget);
        await tester.tap(find.text('Unité').last);
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip('Trier par'));
        await tester.pumpAndSettle();
        expect(find.byIcon(Icons.arrow_downward), findsOneWidget);
      });

      group('copies the selected lines as they read', () {
        /// The unit [id] of the type [type], as a line names it.
        String unit(WidgetTester tester, String id, String type) => tester.l10n
            .unitNamed(drawnUnitName(id), tester.l10n.unitTypeName(type));

        testWidgets('each on its own line, selected with the mouse on a wide '
            'screen', (tester) async {
          final copied = captureClipboard(tester);
          when(() => repository.read('b-1')).thenAnswer((_) async => _log);
          await pump(tester, const BattleLogPage(battleId: 'b-1'));
          final l10n = tester.l10n;

          await tester.dragSelect(
            find.text('0:00:40'),
            find.text(l10n.battleLogMoving('0:02:00')),
          );
          await tester.sendShortcut(LogicalKeyboardKey.keyC);

          expect(
            copied(),
            equals(
              '0:00:40 · Lou · ${unit(tester, 'soldier-2', 'soldier')}'
              ' · ${l10n.battleLogMoving('0:01:00')}\n'
              '0:00:50 · ${l10n.battleLogYou('Camille')}'
              ' · ${unit(tester, 'mortar-1', 'mortar')}'
              ' · ${l10n.battleLogOrder('move', '10, 20')}'
              ' · ${l10n.battleLogMoving('0:02:00')}',
            ),
          );
        });

        testWidgets('selected with a long press on a phone', (tester) async {
          final copied = captureClipboard(tester);
          when(() => repository.read('b-1')).thenAnswer((_) async => _log);
          await pump(
            tester,
            const BattleLogPage(battleId: 'b-1'),
            size: const Size(400, 800),
          );
          final l10n = tester.l10n;
          final first = find.textContaining('Lou');
          final last = find.textContaining(l10n.battleLogMoving('0:02:00'));

          final finger = await tester.startGesture(
            tester.getTopLeft(first) + const Offset(2, 8),
          );
          await tester.pump(kLongPressTimeout);
          await finger.moveTo(tester.getBottomRight(last) - const Offset(2, 8));
          await tester.pump();
          await finger.up();
          await tester.pumpAndSettle();
          await tester.tap(find.text(tester.materialL10n.copyButtonLabel));
          await tester.pumpAndSettle();

          expect(
            copied(),
            equals(
              '0:00:40 — Lou · ${unit(tester, 'soldier-2', 'soldier')}\n'
              '${l10n.battleLogMoving('0:01:00')}\n'
              '0:00:50 — ${l10n.battleLogYou('Camille')}'
              ' · ${unit(tester, 'mortar-1', 'mortar')}\n'
              '${l10n.battleLogOrder('move', '10, 20')}\n'
              '${l10n.battleLogMoving('0:02:00')}',
            ),
          );
        });
      });

      group('the button that copies all lines', () {
        /// A log longer than any screen.
        final long = (
          sectionId: 's-blue',
          lines: [
            for (var second = 0; second < 500; second++)
              LogLine(
                at: Duration(seconds: second),
                sectionId: second.isEven ? 's-blue' : 's-red',
                player: second.isEven ? 'Camille' : 'Lou',
              ),
          ],
        );

        testWidgets('copies them all, those off the screen too, and says how '
            'many', (tester) async {
          final copied = captureClipboard(tester);
          when(() => repository.read('b-1')).thenAnswer((_) async => long);
          await pump(tester, const BattleLogPage(battleId: 'b-1'));

          await tester.tap(find.byTooltip(tester.l10n.battleLogCopy));
          await tester.pumpAndSettle();

          final rows = copied()!.split('\n');
          expect(rows, hasLength(500));
          expect(rows.first, equals('0:00:00 · Camille (you)'));
          expect(rows.last, equals('0:08:19 · Lou'));
          expect(find.text(tester.l10n.battleLogCopied(500)), findsOneWidget);
        });

        testWidgets('copies only what the filter keeps, in the order of the '
            'screen', (tester) async {
          final copied = captureClipboard(tester);
          when(() => repository.read('b-1')).thenAnswer((_) async => long);
          await pump(tester, const BattleLogPage(battleId: 'b-1'));
          await tester.enterText(find.byType(TextField), 'lou 0:08:1');
          await tester.tap(find.text(tester.l10n.battleLogTime));
          await tester.pumpAndSettle();

          await tester.tap(find.byTooltip(tester.l10n.battleLogCopy));
          await tester.pumpAndSettle();

          expect(
            copied(),
            equals(
              '0:08:19 · Lou\n0:08:17 · Lou\n0:08:15 · Lou\n'
              '0:08:13 · Lou\n0:08:11 · Lou',
            ),
          );
        });

        testWidgets('is there on a phone, in French', (tester) async {
          final copied = captureClipboard(tester);
          when(() => repository.read('b-1')).thenAnswer((_) async => _log);
          await pump(
            tester,
            const BattleLogPage(battleId: 'b-1'),
            size: const Size(400, 800),
            locale: const Locale('fr'),
          );

          await tester.tap(find.byTooltip('Copier toutes les lignes'));
          await tester.pumpAndSettle();

          expect(copied(), contains('En route, arrive à 0:02:00'));
          expect(find.text('3 lignes copiées'), findsOneWidget);
        });

        testWidgets('works from the keyboard alone', (tester) async {
          final copied = captureClipboard(tester);
          when(() => repository.read('b-1')).thenAnswer((_) async => _log);
          await pump(tester, const BattleLogPage(battleId: 'b-1'));
          final icon = tester.element(find.byIcon(Icons.copy_all));

          for (
            var tab = 0;
            tab < 10 && !Focus.of(icon).hasPrimaryFocus;
            tab++
          ) {
            await tester.sendKeyEvent(LogicalKeyboardKey.tab);
            await tester.pump();
          }
          await tester.sendKeyEvent(LogicalKeyboardKey.enter);
          await tester.pumpAndSettle();

          expect(copied(), contains('Lou'));
        });

        testWidgets('is off while no line matches', (tester) async {
          when(() => repository.read('b-1')).thenAnswer((_) async => _log);
          await pump(tester, const BattleLogPage(battleId: 'b-1'));
          await tester.enterText(find.byType(TextField), 'nothing like it');
          await tester.pumpAndSettle();

          expect(
            tester
                .widget<IconButton>(
                  find.widgetWithIcon(IconButton, Icons.copy_all),
                )
                .onPressed,
            isNull,
          );
        });

        testWidgets('says so when the clipboard refuses', (tester) async {
          captureClipboard(tester);
          tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
            SystemChannels.platform,
            (call) async => call.method == 'Clipboard.setData'
                ? throw PlatformException(code: 'error')
                : null,
          );
          when(() => repository.read('b-1')).thenAnswer((_) async => _log);
          await pump(tester, const BattleLogPage(battleId: 'b-1'));

          await tester.tap(find.byTooltip(tester.l10n.battleLogCopy));
          await tester.pumpAndSettle();

          expect(find.text(tester.l10n.battleLogCopyFailed), findsOneWidget);
          expect(find.text(tester.l10n.battleLogCopied(3)), findsNothing);
        });
      });

      testWidgets('the message of a filter no line matches can be copied', (
        tester,
      ) async {
        when(() => repository.read('b-1')).thenAnswer((_) async => _log);
        await pump(tester, const BattleLogPage(battleId: 'b-1'));
        await tester.enterText(find.byType(TextField), 'nothing like it');
        await tester.pumpAndSettle();

        await tester.expectCopyable(find.text(tester.l10n.battleLogNoMatch));
      });

      testWidgets('the message of an empty log can be copied', (tester) async {
        when(() => repository.read('b-1'))
            .thenAnswer((_) async => (sectionId: 's-1', lines: <LogLine>[]));
        await pump(tester, const BattleLogPage(battleId: 'b-1'));

        await tester.expectCopyable(find.text(tester.l10n.battleLogEmpty));
      });

      testWidgets('why a log is not shown can be copied', (tester) async {
        when(() => repository.read('b-1'))
            .thenThrow(const BattleLogFailure(BattleLogFailureReason.notReady));
        await pump(tester, const BattleLogPage(battleId: 'b-1'));

        await tester.expectCopyable(
          find.text(
            tester.l10n.battleLogProblem(BattleLogFailureReason.notReady.name),
          ),
        );
      });

      testWidgets('the note of a live log can be copied', (tester) async {
        final battle = MockBattleRepository();
        when(() => battle.battleId).thenReturn('b-1');
        when(() => battle.requestLog(0)).thenAnswer(
          (_) async =>
              LogReply(from: 0, total: 3, lines: encodeLogLines(_log.lines)),
        );
        when(() => repository.playerNames('b-1', any()))
            .thenAnswer((_) async => const {});
        await pump(
          tester,
          RepositoryProvider<BattleRepository>.value(
            value: battle,
            child: const BattleLogPage(battleId: 'b-1', sectionId: 's-blue'),
          ),
        );

        await tester.expectCopyable(find.text(tester.l10n.battleLogLiveNote));
      });

      testWidgets('decision 249 a live log says what it holds, and is read '
          'again by a button, keeping the filter', (tester) async {
        final battle = MockBattleRepository();
        when(() => battle.battleId).thenReturn('b-1');
        when(() => battle.requestLog(0)).thenAnswer(
          (_) async =>
              LogReply(from: 0, total: 3, lines: encodeLogLines(_log.lines)),
        );
        // The backend names the players the host knows by their accounts.
        when(
          () => repository.playerNames('b-1', any()),
        ).thenAnswer((_) async => const {'Camille': 'Camille', 'Lou': 'Lou'});

        await pump(
          tester,
          Builder(
            builder: (context) => TextButton(
              onPressed: () =>
                  Navigator.of(context)
                      .push(BattleLogPage.liveRoute(battle, 's-blue')),
              child: const Text('open'),
            ),
          ),
        );
        await tester.tap(find.text('open'));
        await tester.pumpAndSettle();
        expect(
          find.textContaining('What your section has seen'),
          findsOneWidget,
        );
        await tester.enterText(find.byType(TextField), 'lou');
        await tester.pumpAndSettle();

        await tester.tap(find.byTooltip(tester.l10n.battleLogRefresh));
        await tester.pumpAndSettle();

        verify(() => battle.requestLog(0)).called(2);
        expect(find.text('Lou'), findsOneWidget);
        expect(find.text('Camille (you)'), findsNothing);
      });

      testWidgets('an ended battle log has no note and no button to read '
          'again', (tester) async {
        when(() => repository.read('b-1')).thenAnswer((_) async => _log);

        await pump(tester, const BattleLogPage(battleId: 'b-1'));

        expect(find.textContaining('What your section has seen'), findsNothing);
        expect(find.byTooltip(tester.l10n.battleLogRefresh), findsNothing);
      });

      testWidgets('M7.18 says when a log is empty', (tester) async {
        when(() => repository.read('b-1'))
            .thenAnswer((_) async => (sectionId: 's-1', lines: <LogLine>[]));

        await pump(tester, const BattleLogPage(battleId: 'b-1'));

        expect(find.text(tester.l10n.battleLogEmpty), findsOneWidget);
      });

      testWidgets('M7.18 says why a log is not shown, and reads it again', (
        tester,
      ) async {
        when(() => repository.read('b-1'))
            .thenThrow(const BattleLogFailure(BattleLogFailureReason.notReady));

        await pump(tester, const BattleLogPage(battleId: 'b-1'));
        expect(
          find.text(
            'The log of this battle is not ready yet. Try again in a moment.',
          ),
          findsOneWidget,
        );

        when(() => repository.read('b-1')).thenAnswer((_) async => _log);
        await tester.tap(find.text(tester.l10n.battleLoadRetry));
        await tester.pumpAndSettle();
        expect(find.text('Lou'), findsOneWidget);
      });
    });

    group('UNIT-45 names', () {
      const given = BattleNames({
        's-red': SectionNames(units: {'soldier-2': 'Red Baron'}),
      });

      testWidgets('a unit shows the name its player gave, read for the '
          'battle of the log', (tester) async {
        final names = namesRepository(given);

        when(() => repository.read('b-1')).thenAnswer((_) async => _log);

        await pump(tester, const BattleLogPage(battleId: 'b-1'), names: names);

        expect(find.text('Red Baron (Soldier)'), findsOneWidget);
        verify(() => names.namesOf('b-1')).called(1);
      });

      testWidgets('the log of an ended battle reads the names of that battle', (
        tester,
      ) async {
        final names = namesRepository(given);
        when(() => repository.read('b-1')).thenAnswer((_) async => _log);

        await pump(
          tester,
          Builder(
            builder: (context) => TextButton(
              onPressed: () =>
                  Navigator.of(context).push(BattleLogPage.route('b-1')),
              child: const Text('open'),
            ),
          ),
          names: names,
        );
        await tester.tap(find.text('open'));
        await tester.pumpAndSettle();

        expect(find.text('Red Baron (Soldier)'), findsOneWidget);
        verify(() => names.namesOf('b-1')).called(1);
      });

      testWidgets('the live log reads the names of its battle', (tester) async {
        final names = namesRepository(given);
        final battle = MockBattleRepository();
        when(() => battle.battleId).thenReturn('b-2');
        when(() => battle.requestLog(any())).thenAnswer((_) async => null);

        await pump(
          tester,
          Builder(
            builder: (context) => TextButton(
              onPressed: () =>
                  Navigator.of(context)
                      .push(BattleLogPage.liveRoute(battle, 's-blue')),
              child: const Text('open'),
            ),
          ),
          names: names,
        );
        await tester.tap(find.text('open'));
        await tester.pumpAndSettle();

        expect(find.byType(BattleLogPage), findsOneWidget);
        verify(() => names.namesOf('b-2')).called(1);
      });
    });

    group(BattleLogsPage, () {
      testWidgets('M7.18 lists the ended battles, and opens the log of one', (
        tester,
      ) async {
        when(() => repository.endedBattles('a-1')).thenAnswer(
          (_) async => [(battleId: 'b-1', mapId: 'valley', warId: 'w-1')],
        );
        when(() => repository.read('b-1')).thenAnswer((_) async => _log);

        await pump(tester, const BattleLogsPage(accountId: 'a-1'));
        expect(find.text(tester.l10n.battleLogsOpen), findsOneWidget);
        expect(find.text('Battle on valley'), findsOneWidget);
        expect(find.text('War w-1'), findsOneWidget);

        await tester.tap(find.text('Battle on valley'));
        await tester.pumpAndSettle();
        expect(find.byType(BattleLogPage), findsOneWidget);
        expect(find.text('Lou'), findsOneWidget);
      });

      testWidgets('M7.18 says when no battle has ended', (tester) async {
        when(() => repository.endedBattles('a-1'))
            .thenAnswer((_) async => const []);

        await pump(tester, const BattleLogsPage(accountId: 'a-1'));

        expect(find.text(tester.l10n.battleLogsNone), findsOneWidget);
        expect(find.text(tester.l10n.battleLoadRetry), findsNothing);
      });

      testWidgets('its message can be copied', (tester) async {
        when(() => repository.endedBattles('a-1'))
            .thenAnswer((_) async => const []);
        await pump(tester, const BattleLogsPage(accountId: 'a-1'));

        await tester.expectCopyable(find.text(tester.l10n.battleLogsNone));
      });

      testWidgets('M7.18 says why it cannot list them, and looks again', (
        tester,
      ) async {
        when(
          () => repository.endedBattles('a-1'),
        ).thenThrow(const BattleLogFailure(BattleLogFailureReason.unreachable));

        await pump(tester, const BattleLogsPage(accountId: 'a-1'));
        expect(
          find.text(
            'Cannot reach the server. Check your connection and try again.',
          ),
          findsOneWidget,
        );

        when(() => repository.endedBattles('a-1'))
            .thenAnswer((_) async => const []);
        await tester.tap(find.text(tester.l10n.battleLoadRetry));
        await tester.pumpAndSettle();
        expect(find.text(tester.l10n.battleLogsNone), findsOneWidget);
      });
    });
  });
}
