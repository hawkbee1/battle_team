import 'dart:async';

import 'package:battle_client/battle_client.dart';
import 'package:battle_protocol/battle_protocol.dart';
import 'package:battle_team/battle/battle.dart';
import 'package:battle_team/battle/data/order_sender.dart';
import 'package:battle_team/shop/bloc/shop_bloc.dart';
import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:logging/logging.dart';
import 'package:mocktail/mocktail.dart';

import '../../helpers/fake_host.dart';
import '../../helpers/helpers.dart';
import '../../helpers/shop_bloc.dart';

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

/// A red soldier [metres] metres east of the HQ.
UnitView _red(String id, double metres) => UnitView(
  unitId: id,
  unitType: 'soldier',
  sectionId: 's-red',
  team: 'red',
  hp: 100,
  maxHp: 100,
  position: Position(50500 + (metres * 100).round(), 5500, 3000),
);

/// A blue soldier of the section on the field.
UnitView _field(String id) => UnitView(
  unitId: id,
  unitType: 'soldier',
  sectionId: 's-blue',
  team: 'blue',
  hp: 100,
  maxHp: 100,
  position: const Position(50600, 5500, 3000),
  weapon: 'rifle',
  private: blueRifleman.private,
);

BattleSnapshot _snapshot(
  List<UnitView> units, {
  int money = 500,
  Duration? lockedUntil,
  Roster? roster = shopRoster,
  List<UnitView> hqs = const [_hq],
}) => BattleSnapshot(
  units: {
    for (final unit in [...units, ...hqs]) unit.unitId: unit,
  },
  relics: const [],
  section: SectionPrivate(
    storagePlaceId: 'hq-blue',
    money: money,
    xp: 0,
    lockedUntil: lockedUntil,
  ),
  roster: roster,
  team: 'blue',
  sectionId: 's-blue',
);

void main() {
  group(ShopBloc, () {
    setUpAll(registerBattleFallbackValues);

    late MockBattleRepository repository;
    late StreamController<BattleSnapshot> snapshots;
    late LogCapture log;

    setUp(() {
      repository = MockBattleRepository();
      snapshots = StreamController<BattleSnapshot>.broadcast(sync: true);
      log = LogCapture();
      addTearDown(() async {
        await log.cancel();
        await snapshots.close();
      });
    });

    /// Following the test's view.
    ShopBloc build() => shopBloc(snapshots.stream, repository: repository);

    /// Lets the bloc follow the view, then sees [units].
    Future<void> see(
      List<UnitView> units, {
      int money = 500,
      Duration? lockedUntil,
      Roster? roster = shopRoster,
      List<UnitView> hqs = const [_hq],
    }) async {
      await pumpEventQueue();
      snapshots.add(
        _snapshot(
          units,
          money: money,
          lockedUntil: lockedUntil,
          roster: roster,
          hqs: hqs,
        ),
      );
    }

    /// Adds [event] and lets it run.
    Future<void> run(ShopBloc shop, ShopEvent event) async {
      shop.add(event);
      await pumpEventQueue();
    }

    test('M7.7 before the host sent its view nothing is known nor expected '
        'refused', () {
      final shop = build();
      addTearDown(shop.close);

      expect(shop.state.roster, isNull);
      expect(shop.state.unitChecks, isEmpty);
      expect(shop.state.weaponChecks, isEmpty);
      expect(shop.state.lockRemaining, isNull);
    });

    group(ShopSubscriptionRequested, () {
      blocTest<ShopBloc, ShopState>(
        'M7.7 follows the section view: roster, money, portal',
        build: build,
        act: (_) => see([blueCommander]),
        verify: (shop) {
          expect(shop.state.roster, equals(shopRoster));
          expect(shop.state.section!.money, equals(500));
          expect(shop.state.portal, equals(_hq.position));
          expect(shop.state.team, equals('blue'));
          expect(shop.state.revision, equals(1));
        },
      );

      blocTest<ShopBloc, ShopState>(
        'M7.7 the portal is its own team HQ, not an enemy one',
        build: build,
        act: (_) => see(
          [blueCommander],
          hqs: const [
            UnitView(
              sectionId: null,
              unitId: 'hq-red',
              unitType: 'hq',
              team: 'red',
              position: Position(1, 1, 1),
              hp: 1,
              maxHp: 1,
            ),
          ],
        ),
        verify: (shop) => expect(shop.state.portal, isNull),
      );

      blocTest<ShopBloc, ShopState>(
        'M7.7 the money updates from the next private state',
        build: build,
        act: (_) async {
          await see([blueCommander]);
          await see([blueCommander], money: 400);
        },
        verify: (shop) => expect(shop.state.section!.money, equals(400)),
      );

      blocTest<ShopBloc, ShopState>(
        'HQ-29 the shop holds the section own units and money only',
        build: build,
        act: (_) => see([
          blueCommander,
          const UnitView(
            unitId: 'x-1',
            unitType: 'soldier',
            sectionId: 's-green',
            team: 'blue',
            hp: 100,
            maxHp: 100,
          ),
          _red('r-1', 500),
        ]),
        verify: (shop) => expect(shop.state.ownUnits, equals([blueCommander])),
      );

      blocTest<ShopBloc, ShopState>(
        'HQ-35 the lock is over when the battle time reaches its end',
        build: build,
        act: (_) => see([blueCommander], lockedUntil: const Duration(hours: 1)),
        verify: (shop) {
          expect(shop.state.lockRemaining, isNull);
          expect(
            shop.state.unitChecks['soldier'],
            equals(const PreCheckPassed()),
          );
        },
      );

      blocTest<ShopBloc, ShopState>(
        'M7.7 with the roster and not the section yet, nothing is expected '
        'refused: the host decides',
        build: build,
        act: (_) async {
          await pumpEventQueue();
          snapshots.add(
            const BattleSnapshot(
              units: {'hq-blue': _hq},
              relics: [],
              roster: shopRoster,
              team: 'blue',
              sectionId: 's-blue',
            ),
          );
        },
        verify: (shop) {
          expect(
            shop.state.unitChecks['soldier'],
            equals(const PreCheckPassed()),
          );
          expect(
            shop.state.weaponChecks[shopRoster.weapons.first.weapon],
            equals(const PreCheckPassed()),
          );
        },
      );

      blocTest<ShopBloc, ShopState>(
        'M7.7 before the battle time is known nothing is expected refused',
        build: () =>
            shopBloc(snapshots.stream, repository: repository, time: null),
        act: (_) => see([blueCommander], money: 0),
        verify: (shop) => expect(
          shop.state.unitChecks['soldier'],
          equals(const PreCheckPassed()),
        ),
      );

      test('stops following the view when closed', () async {
        final shop = build();
        await pumpEventQueue();

        await shop.close();

        expect(snapshots.hasListener, isFalse);
      });
    });

    group(ShopTicked, () {
      // Fake time: `tester.pump` moves the bloc's ticker on.
      testWidgets('HQ-35 comes every second once the shop follows the view', (
        tester,
      ) async {
        final shop = build()..add(const ShopSubscriptionRequested());
        await tester.pump();
        snapshots.add(
          _snapshot([
            blueCommander,
          ], lockedUntil: const Duration(hours: 1, seconds: 1)),
        );
        await tester.pump();
        expect(shop.state.lockRemaining, equals(const Duration(seconds: 1)));

        when(() => repository.battleTime)
            .thenReturn(const Duration(hours: 1, seconds: 1));
        await tester.pump(const Duration(seconds: 1));

        expect(shop.state.lockRemaining, isNull);
        // Its ticks stop at once; made in fake time, it is not awaited.
        unawaited(shop.close());
      });

      blocTest<ShopBloc, ShopState>(
        'HQ-35 the lock counts down between the host messages, and the '
        'purchases come on once it ends',
        build: build,
        act: (shop) async {
          await see([
            blueCommander,
          ], lockedUntil: const Duration(hours: 1, seconds: 1));
          expect(shop.state.lockRemaining, equals(const Duration(seconds: 1)));
          expect(
            shop.state.unitChecks['soldier'],
            equals(const PreCheckRefused(PreCheckRefusal.sectionLocked)),
          );
          when(() => repository.battleTime)
              .thenReturn(const Duration(hours: 1, seconds: 1));
          await run(shop, const ShopTicked());
        },
        verify: (shop) {
          expect(shop.state.lockRemaining, isNull);
          expect(
            shop.state.unitChecks['soldier'],
            equals(const PreCheckPassed()),
          );
        },
      );
    });

    group(ShopUnitPurchaseRequested, () {
      blocTest<ShopBloc, ShopState>(
        'ECO-04 buying a unit sends BuyUnit and shows the answer',
        build: build,
        act: (shop) async {
          await see([blueCommander]);
          await run(shop, const ShopUnitPurchaseRequested('soldier'));
        },
        verify: (shop) {
          verify(() => repository.send(const BuyUnit(unitType: 'soldier')))
              .called(1);
          expect(
            shop.state.notice,
            equals(const PurchaseNotice(order: 'buy_unit', item: 'soldier')),
          );
          expect(
            log.records.map((r) => r.message),
            equals(['order buy_unit sent', 'order buy_unit accepted']),
          );
        },
      );

      blocTest<ShopBloc, ShopState>(
        'ECO-05 a radio is bought the same way',
        build: build,
        act: (shop) async {
          await see([blueCommander]);
          await run(shop, const ShopUnitPurchaseRequested('radio'));
        },
        verify: (_) =>
            verify(() => repository.send(const BuyUnit(unitType: 'radio')))
                .called(1),
      );

      blocTest<ShopBloc, ShopState>(
        'ECO-05 not enough money is refused with the reason, nothing sent',
        build: build,
        act: (shop) async {
          await see([blueCommander], money: 99);
          expect(
            shop.state.unitChecks['soldier'],
            equals(const PreCheckRefused(PreCheckRefusal.notEnoughMoney)),
          );
          await run(shop, const ShopUnitPurchaseRequested('soldier'));
        },
        verify: (shop) {
          verifyNever(() => repository.send(any()));
          expect(
            shop.state.notice,
            equals(
              const PurchaseNotice(
                order: 'buy_unit',
                item: 'soldier',
                refusal: 'not_enough_money',
              ),
            ),
          );
          expect(log.records.last.level, equals(Level.WARNING));
          expect(
            log.records.last.message,
            equals('order buy_unit not sent: not_enough_money'),
          );
        },
      );

      blocTest<ShopBloc, ShopState>(
        'HQ-35 HQ-46 a locked section buys nothing and shows the lock',
        build: build,
        act: (shop) async {
          await see([blueCommander], lockedUntil: const Duration(hours: 25));
          expect(shop.state.lockRemaining, equals(const Duration(hours: 24)));
          expect(
            shop.state.unitChecks['soldier'],
            equals(const PreCheckRefused(PreCheckRefusal.sectionLocked)),
          );
          await run(shop, const ShopUnitPurchaseRequested('soldier'));
        },
        verify: (shop) {
          verifyNever(() => repository.send(any()));
          expect(shop.state.notice!.refusal, equals('section_locked'));
        },
      );

      blocTest<ShopBloc, ShopState>(
        'decision 250 nothing is bought while the commander is stored',
        build: build,
        act: (shop) async {
          await see([storedCommander]);
          expect(
            shop.state.unitChecks['soldier'],
            equals(const PreCheckRefused(PreCheckRefusal.commanderNotDeployed)),
          );
          await run(shop, const ShopUnitPurchaseRequested('soldier'));
        },
        verify: (shop) {
          verifyNever(() => repository.send(any()));
          expect(shop.state.notice!.refusal, equals('commander_not_deployed'));
        },
      );

      blocTest<ShopBloc, ShopState>(
        'HQ-36 HQ-46 an enemy the section sees within 20 m of the portal '
        'blocks a purchase',
        build: build,
        act: (shop) async {
          await see([blueCommander, _red('r-1', 10)]);
          expect(
            shop.state.unitChecks['soldier'],
            equals(const PreCheckRefused(PreCheckRefusal.arrivalBlocked)),
          );
          await run(shop, const ShopUnitPurchaseRequested('soldier'));
        },
        verify: (shop) {
          verifyNever(() => repository.send(any()));
          expect(shop.state.notice!.refusal, equals('arrival_blocked'));
        },
      );

      blocTest<ShopBloc, ShopState>(
        'decision 237 an enemy the section does not see gives no clue: the '
        'order is sent and the host refusal shows',
        build: build,
        act: (shop) async {
          await see([blueCommander]);
          when(() => repository.send(any()))
              .thenAnswer((_) async => 'arrival_blocked');
          await run(shop, const ShopUnitPurchaseRequested('soldier'));
        },
        verify: (shop) {
          verify(() => repository.send(const BuyUnit(unitType: 'soldier')))
              .called(1);
          expect(shop.state.notice!.refusal, equals('arrival_blocked'));
          expect(
            log.records.last.message,
            equals('order buy_unit refused arrival_blocked'),
          );
          for (final text in log.texts) {
            expect(text, isNot(contains('r-1')));
          }
        },
      );

      blocTest<ShopBloc, ShopState>(
        'ECO-04 UNIT-39 a section with no room buys no unit',
        build: build,
        act: (shop) async {
          await see([
            blueCommander,
            for (var i = 0; i < 4; i++) _field('f-$i'),
          ]);
          expect(
            shop.state.unitChecks['soldier'],
            equals(const PreCheckRefused(PreCheckRefusal.noRoom)),
          );
          await run(shop, const ShopUnitPurchaseRequested('soldier'));
        },
        verify: (shop) {
          verifyNever(() => repository.send(any()));
          expect(shop.state.notice!.refusal, equals('no_room'));
        },
      );

      blocTest<ShopBloc, ShopState>(
        'M7.7 an order that cannot go out says so and is logged severe',
        build: build,
        act: (shop) async {
          await see([blueCommander]);
          when(() => repository.send(any())).thenThrow(StateError('closed'));
          await run(shop, const ShopUnitPurchaseRequested('soldier'));
        },
        verify: (shop) {
          expect(shop.state.notice!.refusal, equals(notSent));
          expect(log.records.last.level, equals(Level.SEVERE));
          expect(log.records.last.message, equals('order buy_unit failed'));
        },
      );

      test('M7.7 an answer that comes after the bloc closed changes '
          'nothing', () async {
        final shop = build();
        await see([blueCommander]);
        final answer = Completer<String?>();
        when(() => repository.send(any())).thenAnswer((_) => answer.future);

        await run(shop, const ShopUnitPurchaseRequested('soldier'));
        await shop.close();
        answer.complete(null);
        await pumpEventQueue();

        expect(shop.state.notice, isNull);
      });
    });

    group(ShopWeaponPurchaseRequested, () {
      blocTest<ShopBloc, ShopState>(
        'COMBAT-27 buying a weapon sends BuyWeapon and needs no room',
        build: build,
        act: (shop) async {
          await see([
            blueCommander,
            for (var i = 0; i < 4; i++) _field('f-$i'),
          ]);
          await run(shop, const ShopWeaponPurchaseRequested('machine_gun'));
        },
        verify: (shop) {
          verify(() => repository.send(const BuyWeapon(weapon: 'machine_gun')))
              .called(1);
          expect(
            shop.state.notice,
            equals(
              const PurchaseNotice(order: 'buy_weapon', item: 'machine_gun'),
            ),
          );
        },
      );

      blocTest<ShopBloc, ShopState>(
        'COMBAT-27 a weapon above the money is refused, nothing sent',
        build: build,
        act: (shop) async {
          await see([blueCommander], money: 399);
          expect(
            shop.state.weaponChecks['anti_tank'],
            equals(const PreCheckRefused(PreCheckRefusal.notEnoughMoney)),
          );
          await run(shop, const ShopWeaponPurchaseRequested('anti_tank'));
        },
        verify: (shop) {
          verifyNever(() => repository.send(any()));
          expect(shop.state.notice!.refusal, equals('not_enough_money'));
        },
      );

      blocTest<ShopBloc, ShopState>(
        'M7.7 something not on the roster is never sent',
        build: build,
        act: (shop) async {
          await see([blueCommander]);
          await run(shop, const ShopUnitPurchaseRequested('tank'));
          await run(shop, const ShopWeaponPurchaseRequested('mortar'));
        },
        verify: (shop) {
          verifyNever(() => repository.send(any()));
          expect(shop.state.notice, isNull);
        },
      );
    });
  });
}
