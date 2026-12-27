import 'package:battle_client/battle_client.dart';
import 'package:battle_protocol/battle_protocol.dart';
import 'package:battle_team/battle/battle.dart';
import 'package:battle_team/battle/orders/place_menu.dart';
import 'package:battle_team/battle/orders/unit_action.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fake_host.dart';
import '../../helpers/log_capture.dart';
import '../../helpers/real_battle.dart';

/// An enemy 540 m from the rifleman: beyond the rifle's 400 m.
const _farEnemy = UnitView(
  unitId: 'r-far',
  unitType: 'soldier',
  sectionId: 's-red',
  team: 'red',
  hp: 100,
  maxHp: 100,
  position: Position(50500, 60000, 3000),
);

/// An ally the blue section sees, 15 m from the rifleman: a soldier of
/// another section of the blue team.
const _ally = UnitView(
  unitId: 'a-1',
  unitType: 'soldier',
  sectionId: 's-green',
  team: 'blue',
  hp: 100,
  maxHp: 100,
  position: Position(50500, 7500, 3000),
);

/// [armedView] with [extra] units in it, and [rifleman] for the rifleman.
SectionView _view({
  UnitView rifleman = blueRifleman,
  List<UnitView> extra = const [],
}) => SectionView(
  weather: 'clear',
  at: armedView.at,
  section: armedView.section,
  units: [blueCommander, rifleman, blueGun, redSoldier, blueHq, ...extra],
  relics: armedView.relics,
  world: armedView.world,
);

/// The rifleman with [ap] AP at hour 1, at 1 AP an hour.
UnitView _rifleman({double ap = 30, Position? at}) => UnitView(
  unitId: 'u-1',
  unitType: 'soldier',
  sectionId: 's-blue',
  team: 'blue',
  hp: 100,
  maxHp: 100,
  position: at ?? blueRifleman.position,
  weapon: 'rifle',
  private: UnitPrivate(
    sightRangeM: 60,
    place: UnitPlace.deployed,
    ap: ApView(value: ap, at: const Duration(hours: 1), perHour: 1, max: 30),
    morale: 100,
    rounds: 10,
    xpEarned: 0,
    xpUnspent: 0,
  ),
);

void main() {
  group('$BattleBloc firing', () {
    late LogCapture log;
    late FakeHost host;
    late BattleBloc cubit;

    setUp(() => log = LogCapture());

    tearDown(() async {
      await log.cancel();
      await cubit.close();
    });

    /// Plays a battle on [view] until the section's view came.
    Future<void> play([SectionView? view]) async {
      host = FakeHost(view: view ?? armedView);
      cubit = realBattleBloc(host)..add(const BattleSubscriptionRequested());
      await pumpEventQueue(times: 500);
      expect(cubit.state.status, BattleStatus.playing);
    }

    /// The host's next update, which changes [units] of the section.
    Future<void> hostSends(HostMessage message) async {
      host.sockets.single.deliver(message);
      await pumpEventQueue(times: 500);
    }

    group('aiming a shot', () {
      test(
        'M7.17 choosing Fire puts the map in aiming mode and sends nothing',
        () async {
          await play();
          await cubit.run(const BattleUnitSelected('u-1'));

          await cubit.run(const BattleActionChosen(UnitAction.fire));

          expect(cubit.state.aiming, UnitAction.fire);
          expect(host.orders, isEmpty);
          // Choosing it again gives it up.
          await cubit.run(const BattleActionChosen(UnitAction.fire));
          expect(cubit.state.aiming, isNull);
        },
      );

      test(
        'COMBAT-11 aims at a unit of another section that it sees',
        () async {
          await play();
          await cubit.run(const BattleUnitSelected('u-1'));
          await cubit.run(const BattleActionChosen(UnitAction.fire));

          await cubit.run(const BattleAimed(AimPoint(unitId: 'r-1')));

          expect(cubit.state.targetId, 'r-1');
          expect(cubit.state.target, redSoldier);
          final pending = cubit.state.pendingAction!;
          expect(pending.order, const Fire(unitId: 'u-1', targetId: 'r-1'));
          expect(pending.isAllowed, isTrue);
          expect(host.orders, isEmpty);
        },
      );

      test('decision 247 a unit of the team, of the section or an ally, is '
          'no target', () async {
        await play(_view(extra: [_ally]));
        await cubit.run(const BattleUnitSelected('u-1'));
        await cubit.run(const BattleActionChosen(UnitAction.fire));

        await cubit.run(const BattleAimed(AimPoint(unitId: 'c-1')));
        await cubit.run(const BattleAimed(AimPoint(unitId: 'a-1')));
        expect(await hintAt(cubit, const AimPoint(unitId: 'a-1')), isNull);
        await cubit.run(const BattleAimed(AimPoint(unitId: 'nobody')));
        await cubit.run(
          const BattleAimed(AimPoint(place: Position(50500, 9000, 0))),
        );

        expect(cubit.state.pendingAction, isNull);
        expect(cubit.state.targetId, isNull);
      });

      test(
        'COMBAT-11 a target the section stops seeing is no target',
        () async {
          await play();
          await cubit.run(const BattleUnitSelected('u-1'));
          await cubit.run(const BattleActionChosen(UnitAction.fire));
          await cubit.run(const BattleAimed(AimPoint(unitId: 'r-1')));

          await hostSends(
            const TickUpdate(at: Duration(hours: 1, seconds: 5), gone: ['r-1']),
          );

          expect(cubit.state.units, isNot(contains('r-1')));
          expect(cubit.state.targetId, isNull);
          expect(cubit.state.pendingAction, isNull);
        },
      );

      test('COMBAT-11 selecting another unit lets the aiming go', () async {
        await play();
        await cubit.run(const BattleUnitSelected('u-1'));
        await cubit.run(const BattleActionChosen(UnitAction.fire));
        await cubit.run(const BattleAimed(AimPoint(unitId: 'r-1')));

        await cubit.run(const BattleUnitSelected('c-1'));

        expect(cubit.state.aiming, isNull);
        expect(cubit.state.targetId, isNull);
        expect(cubit.state.pendingAction, isNull);
      });

      test('an aim needs a unit, an action and a game in progress', () async {
        await play();

        // No unit selected, no action chosen.
        await cubit.run(const BattleAimed(AimPoint(unitId: 'r-1')));
        await cubit.run(const BattleUnitSelected('u-1'));
        await cubit.run(const BattleAimed(AimPoint(unitId: 'r-1')));
        await cubit.run(const BattleActionChosen(UnitAction.view));
        await cubit.run(const BattleAimed(AimPoint(unitId: 'r-1')));

        expect(cubit.state.pendingAction, isNull);
      });
    });

    group('an HQ', () {
      /// The red HQ, a unit (decision 265), 25 m east of the rifleman:
      /// within the rifle's 30 m (decision 266).
      const redHq = UnitView(
        sectionId: null,
        unitId: 'hq-red',
        unitType: 'hq',
        team: 'red',
        position: Position(53000, 6000, 3000),
        hp: 200,
        maxHp: 200,
      );

      Future<void> playWithRedHq() => play(
        SectionView(
          weather: 'clear',
          at: armedView.at,
          section: armedView.section,
          units: [...armedView.units, redHq],
          relics: armedView.relics,
          world: armedView.world,
        ),
      );

      test('COMBAT-15 an enemy HQ it sees is a target, kept after the shot '
          'and through the next update', () async {
        await playWithRedHq();
        await cubit.run(const BattleUnitSelected('u-1'));
        await cubit.run(const BattleActionChosen(UnitAction.fire));

        expect(
          (await hintAt(cubit, const AimPoint(unitId: 'hq-red')))?.targetType,
          'hq',
        );
        expect(
          (await hintAt(cubit, const AimPoint(unitId: 'hq-red')))?.targetId,
          equals('hq-red'),
        );
        await cubit.run(const BattleAimed(AimPoint(unitId: 'hq-red')));

        expect(cubit.state.targetId, 'hq-red');
        expect(cubit.state.target, redHq);
        expect(cubit.state.targetTypeOf('hq-red'), 'hq');
        final pending = cubit.state.pendingAction!;
        expect(pending.order, const Fire(unitId: 'u-1', targetId: 'hq-red'));
        expect(pending.isAllowed, isTrue);

        await hostSends(const TickUpdate(at: Duration(hours: 1, seconds: 5)));
        expect(cubit.state.targetId, 'hq-red');
        expect(cubit.state.pendingAction?.targetId, 'hq-red');

        await cubit.run(const BattleConfirmed());

        expect(host.orders, [const Fire(unitId: 'u-1', targetId: 'hq-red')]);
        expect(cubit.state.targetId, 'hq-red');
        expect(
          cubit.state.pendingAction?.order,
          const Fire(unitId: 'u-1', targetId: 'hq-red'),
        );
      });

      test('decision 247 the own HQ is no target', () async {
        await playWithRedHq();
        await cubit.run(const BattleUnitSelected('u-1'));
        await cubit.run(const BattleActionChosen(UnitAction.fire));

        await cubit.run(const BattleAimed(AimPoint(unitId: 'hq-blue')));
        await cubit.run(const BattleAimed(AimPoint(unitId: 'hq-green')));

        expect(cubit.state.pendingAction, isNull);
        expect(cubit.state.targetId, isNull);
        expect(cubit.state.targetTypeOf('hq-green'), isNull);
      });

      test('COMBAT-11 an HQ the section stops seeing is no target', () async {
        await playWithRedHq();
        await cubit.run(const BattleUnitSelected('u-1'));
        await cubit.run(const BattleActionChosen(UnitAction.fire));
        await cubit.run(const BattleAimed(AimPoint(unitId: 'hq-red')));

        await hostSends(
          const TickUpdate(
            at: Duration(hours: 1, seconds: 5),
            gone: ['hq-red'],
          ),
        );

        expect(cubit.state.targetId, isNull);
        expect(cubit.state.pendingAction, isNull);
      });
    });

    group('fire', () {
      Future<void> aimAtEnemy(String unit, String enemy) async {
        await cubit.run(BattleUnitSelected(unit));
        await cubit.run(const BattleActionChosen(UnitAction.fire));
        await cubit.run(BattleAimed(AimPoint(unitId: enemy)));
      }

      test('COMBAT-11 fires at the target it sees, once confirmed, and keeps '
          'it in focus with the next shot prepared', () async {
        await play();
        await aimAtEnemy('u-1', 'r-1');

        await cubit.run(const BattleConfirmed());

        expect(host.orders, [const Fire(unitId: 'u-1', targetId: 'r-1')]);
        expect(
          cubit.state.notice,
          const OrderNotice(order: 'fire', unitId: 'u-1'),
        );
        // The target stays in focus and the aiming on: Confirm fires again.
        expect(cubit.state.aiming, UnitAction.fire);
        expect(cubit.state.targetId, 'r-1');
        expect(
          cubit.state.pendingAction?.order,
          const Fire(unitId: 'u-1', targetId: 'r-1'),
        );

        await cubit.run(const BattleConfirmed());

        expect(host.orders, hasLength(2));
        expect(cubit.state.targetId, 'r-1');
      });

      test('a shot the player moved on from while it went is not prepared '
          'again', () async {
        await play();
        await aimAtEnemy('u-1', 'r-1');

        final sent = cubit.run(const BattleConfirmed());
        await cubit.run(const BattleUnitSelected('g-1'));
        await sent;

        expect(host.orders, [const Fire(unitId: 'u-1', targetId: 'r-1')]);
        expect(cubit.state.selectedId, 'g-1');
        expect(cubit.state.aiming, isNull);
        expect(cubit.state.pendingAction, isNull);
      });

      test('COMBAT-11 a target beyond the range is previewed refused and '
          'not fired at; it stays aimed at, refused', () async {
        await play(_view(extra: [_farEnemy]));
        await aimAtEnemy('u-1', 'r-far');

        expect(cubit.state.pendingAction!.refusal, 'out_of_range');
        await cubit.run(const BattleConfirmed());

        expect(host.orders, isEmpty);
        expect(cubit.state.notice?.refusal, 'out_of_range');
        expect(cubit.state.targetId, 'r-far');
        expect(cubit.state.pendingAction!.refusal, 'out_of_range');
      });

      test("COMBAT-06 a shot beyond the unit's AP is off: nothing is chosen "
          'or sent', () async {
        await play(_view(rifleman: _rifleman(ap: 0.5)));
        await cubit.run(const BattleUnitSelected('u-1'));

        final fire = cubit.state.actionBar.firstWhere(
          (slot) => slot.action == UnitAction.fire,
        );
        await cubit.run(const BattleActionChosen(UnitAction.fire));

        // 5 AP a shot, 0.5 held.
        expect(fire.refusal, 'not_enough_ap');
        expect(cubit.state.aiming, isNull);
        expect(cubit.state.notice?.refusal, 'not_enough_ap');
        expect(host.orders, isEmpty);
      });

      test('COMBAT-06 the AP the player confirms with are those of now, not '
          "of the preview's", () async {
        await play();
        await aimAtEnemy('u-1', 'r-1');
        // The unit spent its AP meanwhile (an update of the host).
        await hostSends(
          TickUpdate(
            at: armedView.at + const Duration(seconds: 1),
            ownUnits: [_rifleman(ap: 0.5)],
          ),
        );
        // The preview was planned again on the update.
        expect(cubit.state.pendingAction!.refusal, 'not_enough_ap');

        await cubit.run(const BattleConfirmed());

        expect(host.orders, isEmpty);
        expect(cubit.state.notice?.refusal, 'not_enough_ap');
      });

      test('UNIT-38 an action the unit lacks is not chosen', () async {
        await play();
        // The commander of the fixtures carries no weapon.
        await cubit.run(const BattleUnitSelected('c-1'));

        await cubit.run(const BattleActionChosen(UnitAction.fire));
        await cubit.run(const BattleActionChosen(UnitAction.reload));
        await cubit.run(const BattleActionChosen(UnitAction.heal));

        expect(host.orders, isEmpty);
        expect(cubit.state.aiming, isNull);
        expect(cubit.state.notice?.refusal, 'no_weapon');
        expect(cubit.state.magazine, isNull);
      });

      test('M7.5 sends nothing before it plays', () async {
        host = FakeHost(view: armedView);
        cubit = realBattleBloc(host);

        await cubit.run(const BattleActionChosen(UnitAction.reload));
        await cubit.run(const BattleConfirmed());
        await cubit.run(const BattleReloaded());

        expect(cubit.state.status, BattleStatus.connecting);
        expect(host.orders, isEmpty);
        expect(cubit.state.notice, isNull);
      });

      test('M7.5 nothing of the weapon or the bar shows for a unit that is '
          'not selected', () async {
        await play();
        await cubit.run(const BattleUnitSelected(null));

        expect(cubit.state.swaps, isEmpty);
        expect(cubit.state.magazine, isNull);
        expect(cubit.state.actionBar, isEmpty);
        expect(cubit.state.aimOverlay, isNull);
      });
    });

    group('pound', () {
      test('decision 244 pound sends one FireAtPosition', () async {
        await play();
        await cubit.run(const BattleUnitSelected('g-1'));
        await cubit.run(const BattleActionChosen(UnitAction.pound));
        expect(cubit.state.aiming, UnitAction.pound);
        const there = Position(51500, 6000, 3000);

        await cubit.run(const BattleAimed(AimPoint(place: there)));
        final pending = cubit.state.pendingAction!;
        expect(
          pending.order,
          const FireAtPosition(unitId: 'g-1', target: there),
        );
        expect(pending.impactRadiusM, isNotNull);
        // A tap prepares the shot, it does not send it.
        expect(host.orders, isEmpty);

        await cubit.run(const BattleConfirmed());

        expect(host.orders, [
          const FireAtPosition(unitId: 'g-1', target: there),
        ]);
        expect(cubit.state.notice?.order, 'fireAtPosition');
        expect(cubit.state.aiming, isNull);
      });

      test('COMBAT-12 only an indirect weapon pounds: the rifleman has no '
          'Pound', () async {
        await play();
        await cubit.run(const BattleUnitSelected('u-1'));

        await cubit.run(const BattleActionChosen(UnitAction.pound));

        expect(cubit.state.aiming, isNull);
        expect(cubit.state.notice, isNull);
        expect(host.orders, isEmpty);
      });

      test(
        'COMBAT-12 a position beyond the range is previewed refused',
        () async {
          await play();
          await cubit.run(const BattleUnitSelected('g-1'));
          await cubit.run(const BattleActionChosen(UnitAction.pound));

          // The mortar reaches 800 m: this is 2,000 m away.
          await cubit.run(
            const BattleAimed(AimPoint(place: Position(250500, 6000, 3000))),
          );
          expect(cubit.state.pendingAction!.refusal, 'out_of_range');
          await cubit.run(const BattleConfirmed());

          expect(host.orders, isEmpty);
          expect(cubit.state.notice?.refusal, 'out_of_range');
        },
      );

      test('M7.17 Escape gives up the preview, then the aiming', () async {
        await play();
        await cubit.run(const BattleUnitSelected('g-1'));
        await cubit.run(const BattleActionChosen(UnitAction.pound));
        await cubit.run(
          const BattleAimed(AimPoint(place: Position(51500, 6000, 3000))),
        );

        await cubit.run(const BattleEscaped());
        expect(cubit.state.pendingAction, isNull);
        expect(cubit.state.aiming, UnitAction.pound);

        await cubit.run(const BattleEscaped());
        expect(cubit.state.aiming, isNull);
        expect(cubit.state.selectedId, 'g-1');

        await cubit.run(const BattleEscaped());
        expect(cubit.state.selectedId, isNull);
        expect(host.orders, isEmpty);
      });
    });

    group('fire aimed', () {
      final aim = Direction.of(0, -1, 0.05);

      test('COMBAT-14 aimed fire from first person sends FireAimed with the '
          "camera's direction", () async {
        await play();
        await cubit.run(const BattleUnitSelected('u-1'));
        await cubit.run(const BattleFirstPersonEntered());
        expect(cubit.state.viewMode, const FirstPersonMode('u-1'));

        await cubit.run(BattleFiredAimed(aim));

        final order = host.orders.single as FireAimed;
        expect(order.unitId, 'u-1');
        expect(order.aim, aim);
        // The battle time the player fired at, as the client shows it.
        expect(order.fireTime, greaterThanOrEqualTo(armedView.at));
        expect(cubit.state.notice?.order, 'fireAimed');
      });

      test('COMBAT-14 from above there is no aim to fire along', () async {
        await play();
        await cubit.run(const BattleUnitSelected('u-1'));

        await cubit.run(BattleFiredAimed(aim));

        expect(host.orders, isEmpty);
        expect(cubit.state.notice, isNull);
      });

      test(
        'decision 183 a mortar does not fly: it is not fired aimed',
        () async {
          await play();
          await cubit.run(const BattleUnitSelected('g-1'));
          await cubit.run(const BattleFirstPersonEntered());

          await cubit.run(BattleFiredAimed(aim));

          expect(host.orders, isEmpty);
          expect(cubit.state.notice?.refusal, 'not_aimed');
        },
      );
    });

    group('reload and swap', () {
      test(
        'COMBAT-33 reloads, and the panel follows the next UnitPrivate',
        () async {
          await play();
          await cubit.run(const BattleUnitSelected('u-1'));
          expect(cubit.state.magazine, 10);

          await cubit.run(const BattleReloaded());
          expect(host.orders, [const Reload(unitId: 'u-1')]);
          expect(cubit.state.notice?.order, 'reload');

          // The host's next update: a full magazine, busy for 3 s.
          final reloaded = UnitView(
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
              rounds: 10,
              xpEarned: 0,
              xpUnspent: 0,
              busyUntil: armedView.at + const Duration(seconds: 3),
            ),
          );
          await hostSends(
            TickUpdate(
              at: armedView.at + const Duration(seconds: 1),
              ownUnits: [reloaded],
            ),
          );

          expect(
            cubit.state.selected?.private?.busyUntil,
            armedView.at + const Duration(seconds: 3),
          );
        },
      );

      test('COMBAT-28 swaps for a spare weapon at the storage place', () async {
        await play();
        await cubit.run(const BattleUnitSelected('u-1'));

        expect(cubit.state.storedWeapons, ['machine_gun']);
        expect(cubit.state.swaps.keys, ['machine_gun']);
        expect(cubit.state.swaps['machine_gun'], const PreCheckPassed());
        await cubit.run(const BattleWeaponSwapped('machine_gun'));

        expect(host.orders, [
          const SwapWeapon(unitId: 'u-1', weapon: 'machine_gun'),
        ]);

        // The host's next update: the new weapon, unloaded, busy for 5 s.
        final swapped = UnitView(
          unitId: 'u-1',
          unitType: 'soldier',
          sectionId: 's-blue',
          team: 'blue',
          hp: 100,
          maxHp: 100,
          position: blueRifleman.position,
          weapon: 'machine_gun',
          private: UnitPrivate(
            sightRangeM: 60,
            place: UnitPlace.deployed,
            ap: blueRifleman.private!.ap,
            morale: 100,
            rounds: 0,
            xpEarned: 0,
            xpUnspent: 0,
            busyUntil: armedView.at + const Duration(seconds: 5),
          ),
        );
        await hostSends(
          TickUpdate(
            at: armedView.at + const Duration(seconds: 1),
            ownUnits: [swapped],
            section: const SectionPrivate(
              money: 0,
              xp: 0,
              storedWeapons: ['rifle'],
            ),
          ),
        );

        expect(cubit.state.selected?.weapon, 'machine_gun');
        expect(cubit.state.selected?.private?.rounds, 0);
        expect(cubit.state.storedWeapons, ['rifle']);
      });

      test('COMBAT-28 away from the storage place it is refused', () async {
        await play(
          _view(
            // 100 m from the HQ.
            rifleman: _rifleman(at: const Position(50500, 15500, 3000)),
          ),
        );
        await cubit.run(const BattleUnitSelected('u-1'));

        await cubit.run(const BattleWeaponSwapped('machine_gun'));

        expect(host.orders, isEmpty);
        expect(cubit.state.notice?.refusal, 'not_at_storage');
      });

      test(
        'COMBAT-26 a weapon the unit type may not use is not offered',
        () async {
          await play();
          await cubit.run(const BattleUnitSelected('g-1'));

          // The mortar uses the mortar only.
          expect(cubit.state.swaps.keys, isEmpty);
          await cubit.run(const BattleWeaponSwapped('machine_gun'));

          expect(host.orders, isEmpty);
          expect(cubit.state.notice?.refusal, 'not_allowed');
        },
      );

      test(
        'decision 151 a weapon the storage does not hold is refused',
        () async {
          await play();
          await cubit.run(const BattleUnitSelected('u-1'));

          await cubit.run(const BattleWeaponSwapped('rifle'));

          expect(host.orders, isEmpty);
          expect(cubit.state.notice?.refusal, 'not_in_storage');
        },
      );
    });

    group('the log', () {
      test('decision 237 says what was not sent, and names no unit', () async {
        await play();
        await cubit.run(const BattleUnitSelected('u-1'));
        await cubit.run(const BattleReloaded());
        await cubit.run(const BattleActionChosen(UnitAction.fire));
        await cubit.run(const BattleAimed(AimPoint(unitId: 'r-1')));
        await cubit.run(BattleFiredAimed(Direction.of(0, -1, 0)));
        await cubit.run(const BattleUnitSelected('c-1'));
        await cubit.run(const BattleActionChosen(UnitAction.fire));

        final lines = log.lines;
        expect(lines, contains('INFO order reload sent'));
        expect(lines, contains('INFO order reload accepted'));
        expect(lines, contains('INFO aiming fire'));
        expect(lines, contains('INFO order fire prepared'));
        expect(lines, contains('WARNING action fire not chosen: no_weapon'));
        // Not a unit, a position or a direction in any record.
        expect(
          log.texts.join('\n'),
          allOf(
            isNot(contains('u-1')),
            isNot(contains('r-1')),
            isNot(contains('c-1')),
            isNot(contains('50500')),
          ),
        );
      });
    });
  });
}
