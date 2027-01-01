import 'dart:async';

import 'package:battle_client/battle_client.dart';
import 'package:battle_protocol/battle_protocol.dart';
import 'package:battle_rules/battle_rules.dart' show drawnUnitName;
import 'package:battle_team/battle/battle.dart';
import 'package:battle_team/l10n/l10n.dart';
import 'package:battle_team/names/names.dart';
import 'package:battle_team/storage/bloc/storage_bloc.dart';
import 'package:battle_team/storage/widgets/storage_confirm_dialog.dart';
import 'package:battle_team/storage/widgets/storage_panel.dart';
import 'package:battle_team/storage/widgets/store_button.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';

import '../../helpers/fake_host.dart';
import '../../helpers/helpers.dart';
import '../../helpers/storage_bloc.dart';

/// The blue HQ, a unit its team owns (decision 265): the storage place of
/// its sections (HQ-03).
const _hq = UnitView(
  sectionId: null,
  unitId: 'hq-blue',
  unitType: 'hq',
  team: 'blue',
  position: Position(50500, 5500, 3000),
  hp: 200,
  maxHp: 200,
);

/// A soldier [id] by its drawn name and its type (decision 260).
String _named(String id) => '${drawnUnitName(id)} (Soldier)';

UnitView _stored(String id, {double ap = 30, double apMax = 30}) => UnitView(
  unitId: id,
  unitType: 'soldier',
  sectionId: 's-blue',
  team: 'blue',
  hp: 80,
  maxHp: 100,
  private: UnitPrivate(
    sightRangeM: 60,
    place: UnitPlace.stored,
    ap: ApView(value: ap, at: const Duration(hours: 1), perHour: 1, max: apMax),
    morale: 100,
    rounds: 10,
    xpEarned: 0,
    xpUnspent: 0,
  ),
);

/// A blue soldier in the field [metres] metres east of the HQ.
UnitView _field(String id, double metres, {String type = 'soldier'}) =>
    UnitView(
      unitId: id,
      unitType: type,
      sectionId: 's-blue',
      team: 'blue',
      hp: 100,
      maxHp: 100,
      position: Position(50500 + (metres * 100).round(), 5500, 3000),
      weapon: 'rifle',
      private: blueRifleman.private,
    );

UnitView _red(double metres) => UnitView(
  unitId: 'r-1',
  unitType: 'soldier',
  sectionId: 's-red',
  team: 'red',
  hp: 100,
  maxHp: 100,
  position: Position(50500 + (metres * 100).round(), 5500, 3000),
);

BattleSnapshot _snapshot(
  List<UnitView> units, {
  SectionPrivate section = const SectionPrivate(
    storagePlaceId: 'hq-blue',
    money: 0,
    xp: 0,
  ),
  Map<String, Duration> recalls = const {},
  List<UnitView> hqs = const [_hq],
}) => BattleSnapshot(
  units: {
    for (final unit in [...units, ...hqs]) unit.unitId: unit,
  },
  relics: const [],
  section: section,
  recalls: recalls,
  team: 'blue',
  sectionId: 's-blue',
);

void main() {
  group('the storage widgets', () {
    setUpAll(registerBattleFallbackValues);

    group('storage widgets', () {
      late MockBattleRepository repository;
      late StreamController<BattleSnapshot> snapshots;
      late StorageBloc cubit;

      setUp(() {
        repository = MockBattleRepository();
        when(() => repository.connection)
            .thenAnswer((_) => const Stream.empty());
        snapshots = StreamController<BattleSnapshot>.broadcast(sync: true);
        cubit = storageBloc(snapshots.stream, repository: repository);
      });

      tearDown(() async {
        await cubit.close();
        await snapshots.close();
      });

      /// Shows [child] over [cubit], after the section saw [snapshot].
      Future<void> pump(
        WidgetTester tester,
        Widget child, {
        required BattleSnapshot snapshot,
        Locale? locale,
      }) async {
        snapshots.add(snapshot);
        await tester.runAsync(pumpEventQueue);
        await tester.pumpWidget(
          MaterialApp(
            locale: locale,
            localizationsDelegates: appLocalizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: Scaffold(
              body: withClock(
                repository,
                child: MultiBlocProvider(
                  providers: [
                    BlocProvider<StorageBloc>.value(value: cubit),
                    BlocProvider<NamesCubit>.value(value: namesCubit()),
                  ],
                  child: SingleChildScrollView(child: child),
                ),
              ),
            ),
          ),
        );
        await tester.pump();
      }

      /// Lets the cubit's order reach the repository and the answer come back.
      Future<void> settle(WidgetTester tester) async {
        await tester.runAsync(pumpEventQueue);
        await tester.pump();
      }

      /// Taps [button], then Confirm in the dialog it opens, and lets the
      /// order go.
      Future<void> tapAndConfirm(WidgetTester tester, String button) async {
        await tester.tap(find.text(button));
        await openDialog(tester);
        await tester.tap(find.text(tester.l10n.orderPreviewConfirm));
        await tester.pump();
        await settle(tester);
      }

      group(StoragePanel, () {
        final selected = <String>[];
        Widget panel({String? selectedId}) =>
            StoragePanel(selectedId: selectedId, onSelect: selected.add);

        setUp(selected.clear);

        testWidgets('a tap on a stored unit selects it; the selected one is '
            'bold', (tester) async {
          await pump(tester, panel(), snapshot: _snapshot([_stored('s-1')]));

          await tester.tap(find.textContaining('(Soldier) · HP'));

          expect(selected, ['s-1']);
          Text label() => tester.widget(find.textContaining('(Soldier) · HP'));
          expect(label().style?.fontWeight, FontWeight.normal);

          await pump(
            tester,
            panel(selectedId: 's-1'),
            snapshot: _snapshot([_stored('s-1')]),
          );

          expect(label().style?.fontWeight, FontWeight.bold);
        });

        testWidgets('HQ-33 lists a stored unit with its cost and deploys it', (
          tester,
        ) async {
          await pump(tester, panel(), snapshot: _snapshot([_stored('s-1')]));

          expect(find.textContaining('Portal: the HQ'), findsOneWidget);
          expect(find.text('Deploying costs 10 AP'), findsOneWidget);
          expect(
            find.text('${_named('s-1')} · HP 80/100 · AP 30.0'),
            findsOneWidget,
          );
          expect(find.text(tester.l10n.storageEmpty), findsNothing);

          await tapAndConfirm(tester, tester.l10n.storageDeploy);

          verify(() => repository.send(const Deploy(unitId: 's-1'))).called(1);
          expect(find.text('deploy accepted'), findsOneWidget);
        });

        testWidgets('HQ-33 an empty storage says so', (tester) async {
          await pump(tester, panel(), snapshot: _snapshot([blueCommander]));

          expect(find.text(tester.l10n.storageEmpty), findsOneWidget);
          expect(find.text(tester.l10n.storageDeploy), findsNothing);
        });

        testWidgets('HQ-29 shows only the section own stored units', (
          tester,
        ) async {
          const other = UnitView(
            unitId: 'x-1',
            unitType: 'mortar',
            sectionId: 's-green',
            team: 'blue',
            hp: 100,
            maxHp: 100,
          );
          await pump(
            tester,
            panel(),
            snapshot: _snapshot([_stored('s-1'), other, redSoldier]),
          );

          expect(find.textContaining('(Soldier) · HP'), findsOneWidget);
          expect(find.textContaining('mortar'), findsNothing);
          expect(find.text(tester.l10n.storageDeploy), findsOneWidget);
        });

        testWidgets(
          'HQ-35 a locked section shows the lock and disables deploy',
          (tester) async {
            await pump(
              tester,
              panel(),
              snapshot: _snapshot(
                [_stored('s-1')],
                section: const SectionPrivate(
                  storagePlaceId: 'hq-blue',
                  money: 0,
                  xp: 0,
                  lockedUntil: Duration(hours: 24, minutes: 30),
                ),
              ),
            );

            expect(
              find.text('Locked for 23.5 h: no unit can deploy'),
              findsOneWidget,
            );
            expect(find.text('The section is locked'), findsOneWidget);
            final button = tester.widget<TextButton>(
              find.widgetWithText(TextButton, tester.l10n.storageDeploy),
            );
            expect(button.onPressed, isNull);

            await tester.tap(
              find.text(tester.l10n.storageDeploy),
              warnIfMissed: false,
            );
            await settle(tester);
            verifyNever(() => repository.send(any()));
          },
        );

        testWidgets('HQ-35 the lock counts down with the battle time', (
          tester,
        ) async {
          await pump(
            tester,
            panel(),
            snapshot: _snapshot(
              [_stored('s-1')],
              section: const SectionPrivate(
                storagePlaceId: 'hq-blue',
                money: 0,
                xp: 0,
                lockedUntil: Duration(hours: 3),
              ),
            ),
          );
          expect(find.text('Locked for 2.0 h: no unit can deploy'), findsOne);

          when(() => repository.battleTime)
              .thenReturn(const Duration(hours: 2, minutes: 30));
          await tick(tester, cubit);

          expect(find.text('Locked for 30 min: no unit can deploy'), findsOne);

          when(() => repository.battleTime)
              .thenReturn(const Duration(hours: 3));
          await tick(tester, cubit);

          expect(find.textContaining('Locked for'), findsNothing);
          final button = tester.widget<TextButton>(
            find.widgetWithText(TextButton, tester.l10n.storageDeploy),
          );
          expect(button.onPressed, isNotNull);
        });

        testWidgets('HQ-36 an enemy within 20 m shows blocked', (tester) async {
          await pump(
            tester,
            panel(),
            snapshot: _snapshot([_stored('s-1'), _red(15)]),
          );

          expect(
            find.text('Blocked: an enemy is within 20 m of the portal'),
            findsOneWidget,
          );
          expect(find.text('An enemy is near the portal'), findsOneWidget);
          expect(
            tester
                .widget<TextButton>(
                  find.widgetWithText(TextButton, tester.l10n.storageDeploy),
                )
                .onPressed,
            isNull,
          );
        });

        testWidgets('UNIT-39 a field as full as the section cap has no room: '
            'deploy is off and says why', (tester) async {
          // Level 1: five units on the field at most.
          await pump(
            tester,
            panel(),
            snapshot: _snapshot([
              _stored('s-1'),
              for (var i = 0; i < 5; i++) _field('f-$i', 100.0 + i),
            ]),
          );

          expect(find.text('No room for one more unit'), findsOneWidget);
          expect(
            tester
                .widget<TextButton>(
                  find.widgetWithText(TextButton, tester.l10n.storageDeploy),
                )
                .onPressed,
            isNull,
          );
        });

        testWidgets('M7.22 the storage panel shows the units on the field '
            'against the cap', (tester) async {
          await pump(
            tester,
            panel(),
            snapshot: _snapshot([
              _stored('s-1'),
              for (var i = 0; i < 4; i++) _field('f-$i', 100.0 + i),
            ]),
          );
          expect(find.text('4 / 5 on the field'), findsOneWidget);

          snapshots.add(
            _snapshot([
              _stored('s-1'),
              for (var i = 0; i < 5; i++) _field('f-$i', 100.0 + i),
            ]),
          );
          await settle(tester);
          expect(find.text('5 / 5 on the field'), findsOneWidget);
        });

        testWidgets('UNIT-39 a field with one place left deploys', (
          tester,
        ) async {
          await pump(
            tester,
            panel(),
            snapshot: _snapshot([
              _stored('s-1'),
              for (var i = 0; i < 4; i++) _field('f-$i', 100.0 + i),
            ]),
          );

          expect(find.text('No room for one more unit'), findsNothing);
          expect(
            tester
                .widget<TextButton>(
                  find.widgetWithText(TextButton, tester.l10n.storageDeploy),
                )
                .onPressed,
            isNotNull,
          );
        });

        testWidgets('decision 237 an enemy the section does not see shows no '
            "block; the host's refusal shows as the host's", (tester) async {
          when(() => repository.send(any()))
              .thenAnswer((_) async => 'blocked_by_enemy');
          await pump(tester, panel(), snapshot: _snapshot([_stored('s-1')]));

          expect(find.textContaining('Blocked'), findsNothing);

          await tapAndConfirm(tester, tester.l10n.storageDeploy);

          expect(
            find.text('deploy refused: An enemy is near the portal'),
            findsOneWidget,
          );
        });

        testWidgets('HQ-33 COMBAT-06 a unit short of AP is refused, button '
            'off', (tester) async {
          await pump(
            tester,
            panel(),
            snapshot: _snapshot([_stored('s-1', ap: 4)]),
          );

          expect(find.text('Not enough AP'), findsOneWidget);
          expect(
            tester
                .widget<TextButton>(
                  find.widgetWithText(TextButton, tester.l10n.storageDeploy),
                )
                .onPressed,
            isNull,
          );
        });

        testWidgets('HQ-32 lists the recalls on their way', (tester) async {
          await pump(
            tester,
            panel(),
            snapshot: _snapshot(
              [_field('u-1', 100)],
              recalls: {'u-1': const Duration(hours: 4)},
            ),
          );

          expect(find.text(tester.l10n.storageRecalls), findsOneWidget);
          expect(
            find.text('${_named('u-1')}: stored in 3.0 h'),
            findsOneWidget,
          );
        });

        testWidgets('HQ-37 lists the prisoners the section holds', (
          tester,
        ) async {
          await pump(
            tester,
            panel(),
            snapshot: _snapshot(
              [_stored('s-1')],
              section: const SectionPrivate(
                storagePlaceId: 'hq-blue',
                money: 0,
                xp: 0,
                prisoners: [
                  JoinedUnit(unitId: 'r-8', unitType: 'sniper'),
                  JoinedUnit(unitId: 'r-9', unitType: 'mortar'),
                ],
              ),
            ),
          );

          expect(find.text('Prisoners (2)'), findsOneWidget);
          expect(find.text('sniper'), findsOneWidget);
          expect(find.text('mortar'), findsOneWidget);
        });

        testWidgets('a portal the section does not see is said', (
          tester,
        ) async {
          await pump(
            tester,
            panel(),
            snapshot: _snapshot([_stored('s-1')], hqs: const []),
          );

          expect(find.text(tester.l10n.storageNotInSight), findsOneWidget);
        });

        testWidgets(
          'is read by a screen reader: headers and labelled buttons',
          (tester) async {
            final handle = tester.ensureSemantics();
            await pump(
              tester,
              panel(),
              snapshot: _snapshot(
                [_stored('s-1')],
                section: const SectionPrivate(
                  storagePlaceId: 'hq-blue',
                  money: 0,
                  xp: 0,
                  prisoners: [JoinedUnit(unitId: 'r-8', unitType: 'sniper')],
                ),
              ),
            );

            expect(
              tester.getSemantics(find.text('Prisoners (1)')),
              matchesSemantics(label: 'Prisoners (1)', isHeader: true),
            );
            expect(
              find.bySemanticsLabel('Deploy ${_named('s-1')}'),
              findsOneWidget,
            );
            expect(
              tester.getSemantics(
                find.bySemanticsLabel('Deploy ${_named('s-1')}'),
              ),
              matchesSemantics(
                label: 'Deploy ${_named('s-1')}',
                isButton: true,
                isEnabled: true,
                hasEnabledState: true,
                hasTapAction: true,
              ),
            );
            expect(find.bySemanticsLabel('Prisoners (1)'), findsOneWidget);
            handle.dispose();
          },
        );

        testWidgets('is in French', (tester) async {
          await pump(
            tester,
            panel(),
            snapshot: _snapshot(
              [_stored('s-1'), _red(5)],
              section: const SectionPrivate(
                storagePlaceId: 'hq-blue',
                money: 0,
                xp: 0,
                lockedUntil: Duration(hours: 5),
              ),
            ),
            locale: const Locale('fr'),
          );

          expect(find.text('Déployer'), findsOneWidget);
          expect(find.text('Déployer coûte 10 PA'), findsOneWidget);
          expect(find.text('0 / 5 sur le terrain'), findsOneWidget);
          expect(
            find.text(
              'Verrouillée pour 4.0 h : aucune unité ne peut se déployer',
            ),
            findsOneWidget,
          );
        });
      });

      group(StoreButton, () {
        Widget button(UnitView unit) => StoreButton(unit: unit);

        testWidgets('HQ-31 next to the portal it stores at once', (
          tester,
        ) async {
          final unit = _field('u-1', 5);
          await pump(tester, button(unit), snapshot: _snapshot([unit]));

          expect(find.text(tester.l10n.storageStoreNow), findsOneWidget);

          await tapAndConfirm(tester, tester.l10n.storageStoreNow);

          verify(() => repository.send(const Store(unitId: 'u-1'))).called(1);
          expect(find.text('store accepted'), findsOneWidget);
        });

        testWidgets('HQ-32 from afar it shows the recall time, then recalls', (
          tester,
        ) async {
          final unit = _field('u-1', 100);
          await pump(tester, button(unit), snapshot: _snapshot([unit]));

          expect(find.text('Recall (6.0 h)'), findsOneWidget);

          await tapAndConfirm(tester, 'Recall (6.0 h)');

          verify(() => repository.send(const Recall(unitId: 'u-1'))).called(1);
          expect(find.text('recall accepted'), findsOneWidget);
        });

        testWidgets('HQ-32 a recall that runs says when the unit is stored', (
          tester,
        ) async {
          final unit = _field('u-1', 100);
          await pump(
            tester,
            button(unit),
            snapshot: _snapshot(
              [unit],
              recalls: {'u-1': const Duration(hours: 4)},
            ),
          );

          expect(find.text('Recalled: stored in 3.0 h'), findsOneWidget);
          expect(
            tester.widget<TextButton>(find.byType(TextButton)).onPressed,
            isNull,
          );
        });

        testWidgets('HQ-30 a unit never stored says why', (tester) async {
          final unit = _field('e-1', 5, type: 'encampment');
          await pump(tester, button(unit), snapshot: _snapshot([unit]));

          expect(find.text('This unit is never stored'), findsOneWidget);
          expect(
            tester.widget<TextButton>(find.byType(TextButton)).onPressed,
            isNull,
          );
        });

        testWidgets("M7.6 shows the host's refusal of an order for its unit "
            'only', (tester) async {
          when(() => repository.send(any()))
              .thenAnswer((_) async => 'not_at_storage');
          final unit = _field('u-1', 5);
          final other = _field('u-2', 5);
          await pump(tester, button(other), snapshot: _snapshot([unit, other]));

          cubit.add(const StorageStoreRequested('u-1'));
          await tester.runAsync(pumpEventQueue);
          await tester.pump();
          expect(find.textContaining('refused'), findsNothing);

          await tapAndConfirm(tester, tester.l10n.storageStoreNow);

          expect(
            find.text('store refused: Not next to the storage place'),
            findsOneWidget,
          );
        });

        testWidgets('is read by a screen reader and in French', (tester) async {
          final handle = tester.ensureSemantics();
          final unit = _field('u-1', 5);
          await pump(
            tester,
            button(unit),
            snapshot: _snapshot([unit]),
            locale: const Locale('fr'),
          );

          expect(find.text('Mettre en réserve'), findsOneWidget);
          expect(
            tester.getSemantics(
              find.bySemanticsLabel('Mettre soldier en réserve'),
            ),
            matchesSemantics(
              label: 'Mettre soldier en réserve',
              isButton: true,
              isEnabled: true,
              hasEnabledState: true,
              hasTapAction: true,
            ),
          );
          handle.dispose();
        });
      });

      group(StorageConfirmDialog, () {
        /// [text] in the open dialog.
        Finder inDialog(String text) => find.descendant(
          of: find.byType(AlertDialog),
          matching: find.text(text),
        );

        FilledButton confirmButton(WidgetTester tester) =>
            tester.widget<FilledButton>(find.byType(FilledButton));

        testWidgets('HQ-31 storing asks first, and Cancel sends nothing', (
          tester,
        ) async {
          final unit = _field('u-1', 5);
          await pump(
            tester,
            StoreButton(unit: unit),
            snapshot: _snapshot([unit]),
          );

          await tester.tap(find.text(tester.l10n.storageStoreNow));
          await openDialog(tester);

          expect(inDialog('Store ${_named('u-1')}?'), findsOneWidget);
          expect(
            inDialog('It is stored at once, next to the portal.'),
            findsOneWidget,
          );
          verifyNever(() => repository.send(any()));

          await tester.tap(find.text(tester.l10n.moveCancel));
          await openDialog(tester);
          await settle(tester);

          expect(find.byType(AlertDialog), findsNothing);
          verifyNever(() => repository.send(any()));
        });

        testWidgets('what the order does can be copied', (tester) async {
          final unit = _field('u-1', 5);
          await pump(
            tester,
            StoreButton(unit: unit),
            snapshot: _snapshot([unit]),
          );
          await tester.tap(find.text(tester.l10n.storageStoreNow));
          await openDialog(tester);

          await tester.expectCopyable(
            inDialog(tester.l10n.storageConfirmStoreBody),
          );
        });

        testWidgets('HQ-32 a recall says how long it takes and that nothing '
            'stops it', (tester) async {
          final unit = _field('u-1', 100);
          await pump(
            tester,
            StoreButton(unit: unit),
            snapshot: _snapshot([unit]),
          );

          await tester.tap(find.text('Recall (6.0 h)'));
          await openDialog(tester);

          expect(inDialog('Recall ${_named('u-1')}?'), findsOneWidget);
          expect(
            inDialog(
              'It is stored in 6.0 h. Nothing stops a recall once started, '
              'and the unit can still die on the way.',
            ),
            findsOneWidget,
          );
          expect(confirmButton(tester).onPressed, isNotNull);
        });

        testWidgets('HQ-33 a deployment says what it costs', (tester) async {
          await pump(
            tester,
            StoragePanel(selectedId: null, onSelect: (_) {}),
            snapshot: _snapshot([_stored('s-1')]),
          );

          await tester.tap(find.text(tester.l10n.storageDeploy));
          await openDialog(tester);

          expect(inDialog('Deploy ${_named('s-1')}?'), findsOneWidget);
          expect(inDialog('It comes out next to the portal.'), findsOneWidget);
          expect(inDialog('Deploying costs 10 AP'), findsOneWidget);
          expect(confirmButton(tester).onPressed, isNotNull);
        });

        testWidgets('HQ-35 a lock that comes while it is open turns Confirm '
            'off and says why', (tester) async {
          await pump(
            tester,
            StoragePanel(selectedId: null, onSelect: (_) {}),
            snapshot: _snapshot([_stored('s-1')]),
          );
          await tester.tap(find.text(tester.l10n.storageDeploy));
          await openDialog(tester);

          snapshots.add(
            _snapshot(
              [_stored('s-1')],
              section: const SectionPrivate(
                storagePlaceId: 'hq-blue',
                money: 0,
                xp: 0,
                lockedUntil: Duration(hours: 24),
              ),
            ),
          );
          await settle(tester);

          expect(inDialog('The section is locked'), findsOneWidget);
          expect(confirmButton(tester).onPressed, isNull);
        });

        testWidgets('HQ-32 a recall that starts while it is open turns Confirm '
            'off', (tester) async {
          final unit = _field('u-1', 100);
          await pump(
            tester,
            StoreButton(unit: unit),
            snapshot: _snapshot([unit]),
          );
          await tester.tap(find.text('Recall (6.0 h)'));
          await openDialog(tester);
          expect(inDialog('Recall ${_named('u-1')}?'), findsOneWidget);

          snapshots.add(
            _snapshot([unit], recalls: const {'u-1': Duration(hours: 4)}),
          );
          await settle(tester);

          expect(inDialog('Store ${_named('u-1')}?'), findsOneWidget);
          expect(confirmButton(tester).onPressed, isNull);
        });

        testWidgets('sends nothing once the battle is closed', (tester) async {
          final unit = _field('u-1', 5);
          await pump(
            tester,
            StoreButton(unit: unit),
            snapshot: _snapshot([unit]),
          );
          await tester.tap(find.text(tester.l10n.storageStoreNow));
          await openDialog(tester);

          await tester.runAsync(cubit.close);
          await tester.tap(find.text(tester.l10n.orderPreviewConfirm));
          await tester.pump();
          await settle(tester);

          verifyNever(() => repository.send(any()));
        });

        testWidgets('is in French', (tester) async {
          final unit = _field('u-1', 5);
          await pump(
            tester,
            StoreButton(unit: unit),
            snapshot: _snapshot([unit]),
            locale: const Locale('fr'),
          );

          await tester.tap(find.text('Mettre en réserve'));
          await openDialog(tester);

          expect(
            inDialog('Mettre ${drawnUnitName('u-1')} (Soldat) en réserve ?'),
            findsOneWidget,
          );
          expect(inDialog('Confirmer'), findsOneWidget);
          expect(inDialog('Annuler'), findsOneWidget);
        });
      });
    });

    group('deploy cost', () {
      late MockStorageBloc cubit;

      setUp(() => cubit = MockStorageBloc());

      /// Pumps the panel over a cubit whose state stores [units], with what
      /// deploying each costs.
      Future<void> pumpCosts(
        WidgetTester tester,
        List<UnitView> units,
        Map<String, double> costs, {
        Locale? locale,
      }) async {
        when(() => cubit.state).thenReturn(
          StorageState(
            units: {for (final unit in units) unit.unitId: unit},
            sectionId: 's-blue',
            deployCosts: costs,
            deployChecks: {
              for (final unit in units) unit.unitId: const PreCheckPassed(),
            },
          ),
        );
        await tester.pumpApp(
          MultiBlocProvider(
            providers: [
              BlocProvider<StorageBloc>.value(value: cubit),
              BlocProvider<NamesCubit>.value(value: namesCubit()),
            ],
            child: Scaffold(
              body: SingleChildScrollView(
                child: StoragePanel(selectedId: null, onSelect: (_) {}),
              ),
            ),
          ),
          locale: locale,
        );
      }

      testWidgets('M7.25 the storage panel shows no deployment cost on the '
          'commander', (tester) async {
        await pumpCosts(tester, [storedCommander], {'c-1': 0});

        expect(find.text(tester.l10n.storageDeployFree), findsOneWidget);
        expect(find.text(tester.l10n.storageDeployCost('0')), findsNothing);
      });

      testWidgets('HQ-33 shows what deploying a stored soldier costs', (
        tester,
      ) async {
        await pumpCosts(tester, [_stored('s-1')], {'s-1': 10});

        expect(find.text(tester.l10n.storageDeployCost('10')), findsOneWidget);
        expect(find.text(tester.l10n.storageDeployFree), findsNothing);
      });

      testWidgets('M7.25 says in French that the commander deploys for no AP', (
        tester,
      ) async {
        await pumpCosts(
          tester,
          [storedCommander],
          {'c-1': 0},
          locale: const Locale('fr'),
        );

        expect(find.text(tester.l10n.storageDeployFree), findsOneWidget);
        expect(tester.l10n.localeName, equals('fr'));
      });
    });
  });
}

/// A second goes by for [storage], made in setUp in real time: it reads the
/// battle time again, then the frame is rebuilt.
Future<void> tick(WidgetTester tester, StorageBloc storage) async {
  storage.add(const StorageTicked());
  await tester.runAsync(pumpEventQueue);
  await tester.pump();
}
