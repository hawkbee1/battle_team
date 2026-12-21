import 'package:battle_protocol/battle_protocol.dart';
import 'package:battle_team/battle/battle.dart';
import 'package:battle_team/battle/orders/aim_hint.dart';
import 'package:battle_team/battle/orders/place_menu.dart';
import 'package:battle_team/battle/orders/unit_action.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fake_host.dart';
import '../../helpers/helpers.dart';
import '../../helpers/move_previewer.dart';
import '../../helpers/real_cubit.dart';

/// The blue section on a flat map: a rifleman, a scout, a medic, an engineer,
/// a mortar, a radio, a commander, two reds in sight, and a relic.
SectionView _view({
  List<UnitView> extra = const [],
  List<RelicView>? relics,
  Iterable<UnitView>? units,
}) => SectionView(
  weather: 'clear',
  at: const Duration(hours: 1),
  section: const SectionPrivate(money: 0, xp: 0),
  units: [
    ...(units ??
        [
          ownUnit('u-1', x: 105, y: 105),
          ownUnit('s-1', type: 'scout', x: 125, y: 105),
          ownUnit('m-1', type: 'medic', x: 115, y: 105),
          ownUnit('e-1', type: 'engineer', x: 135, y: 105),
          ownUnit('g-1', type: 'mortar', weapon: 'mortar', rounds: 1),
          ownUnit('r-1', type: 'radio', weapon: null, x: 145, y: 105),
          // 20 m from the rifleman: within the rifle's 30 m (decision 266).
          redUnit('x-1', x: 105, y: 125),
        ]),
    ...extra,
    // The team's HQ, its storage place (HQ-03).
    const UnitView(
      sectionId: null,
      unitId: 'hq-blue',
      unitType: 'hq',
      team: 'blue',
      position: Position(0, 0, 0),
      hp: 200,
      maxHp: 200,
    ),
  ],
  relics: relics ?? [relicAt(110, 105)],
  world: const [],
);

void main() {
  group('$BattleCubit orders', () {
    late LogCapture log;
    late FakeHost host;
    late BattleCubit cubit;

    setUp(() => log = LogCapture());

    tearDown(() async {
      await log.cancel();
      await cubit.close();
    });

    Future<void> play([SectionView? view]) async {
      host = FakeHost(view: view ?? _view());
      cubit = realCubit(host, previewer: testMovePreviewer())..start();
      await pumpEventQueue(times: 500);
      expect(cubit.state.status, BattleStatus.playing);
    }

    Future<void> hostSends(HostMessage message) async {
      host.sockets.single.deliver(message);
      await pumpEventQueue(times: 500);
    }

    Future<void> choose(String unit, UnitAction action) async {
      cubit.select(unit);
      await cubit.chooseAction(action);
    }

    group('the flow', () {
      test(
        'M7.17 a tap on the ground sends no order: no action, no aim',
        () async {
          await play();
          cubit.select('u-1');

          await cubit.aimAt(const AimPoint(place: Position(12000, 10500, 0)));

          expect(cubit.state.pendingMove, isNull);
          expect(cubit.state.pendingAction, isNull);
          expect(host.orders, isEmpty);
        },
      );

      test(
        'M7.17 Move: the place is previewed, Confirm sends the Move',
        () async {
          await play();
          await choose('u-1', UnitAction.move);
          expect(cubit.state.aiming, UnitAction.move);

          await cubit.aimAt(const AimPoint(place: Position(12000, 10500, 0)));
          expect(cubit.state.pendingMove, isNotNull);
          expect(host.orders, isEmpty);
          await cubit.confirm();

          expect(host.orders.single, isA<Move>());
          expect(cubit.state.aiming, isNull);
          expect(cubit.state.pendingMove, isNull);
        },
      );

      test(
        'M7.17 Escape cancels the aiming, and the preview before it',
        () async {
          await play();
          await choose('u-1', UnitAction.move);
          await cubit.aimAt(const AimPoint(place: Position(12000, 10500, 0)));

          cubit.escape();
          expect(cubit.state.pendingMove, isNull);
          expect(cubit.state.aiming, UnitAction.move);

          cubit.escape();
          expect(cubit.state.aiming, isNull);
          expect(host.orders, isEmpty);
        },
      );

      test('M7.17 choosing another action leaves the first one', () async {
        await play();
        await choose('u-1', UnitAction.move);
        await cubit.aimAt(const AimPoint(place: Position(12000, 10500, 0)));

        await cubit.chooseAction(UnitAction.fire);

        expect(cubit.state.aiming, UnitAction.fire);
        expect(cubit.state.pendingMove, isNull);
      });

      test(
        'M7.17 an action that happens at once: reload, the unit view',
        () async {
          await play();
          cubit.select('u-1');

          await cubit.chooseAction(UnitAction.reload);
          expect(host.orders, [const Reload(unitId: 'u-1')]);
          expect(cubit.state.aiming, isNull);

          await cubit.chooseAction(UnitAction.view);
          expect(cubit.state.viewMode, const FirstPersonMode('u-1'));
          await cubit.chooseAction(UnitAction.view);
          expect(cubit.state.viewMode, isA<TopDownMode>());
        },
      );

      test(
        'M7.17 storing is for the storage cubit: nothing happens here',
        () async {
          await play();
          cubit.select('u-1');

          await cubit.chooseAction(UnitAction.store);

          expect(cubit.state.aiming, isNull);
          expect(host.orders, isEmpty);
        },
      );

      test('M7.17 an action the bar of the unit lacks is not chosen', () async {
        await play();
        cubit.select('r-1');

        await cubit.chooseAction(UnitAction.capture);
        await cubit.chooseAction(UnitAction.observe);

        expect(cubit.state.aiming, isNull);
        expect(cubit.state.pendingAction, isNull);
        expect(cubit.state.notice, isNull);
      });

      test(
        'M7.17 nothing is chosen with no unit, or before the battle',
        () async {
          host = FakeHost(view: _view());
          cubit = realCubit(host);

          await cubit.chooseAction(UnitAction.move);
          expect(cubit.state.aiming, isNull);

          await play();
          await cubit.chooseAction(UnitAction.move);
          expect(cubit.state.aiming, isNull);
        },
      );

      test('M7.17 confirming nothing sends nothing', () async {
        await play();
        cubit.select('u-1');

        await cubit.confirm();

        expect(host.orders, isEmpty);
      });

      test('M7.17 a preview of a unit that is gone is dropped', () async {
        await play();
        await choose('g-1', UnitAction.pound);
        await cubit.aimAt(const AimPoint(place: Position(30000, 10500, 0)));
        expect(cubit.state.pendingAction, isNotNull);

        await hostSends(
          const TickUpdate(at: Duration(hours: 1, seconds: 5), gone: ['g-1']),
        );

        expect(cubit.state.pendingAction, isNull);
      });
    });

    group('the roles', () {
      test(
        'RELIC-05 Capture: aim a relic, see the cost, Confirm sends it',
        () async {
          await play();
          await choose('u-1', UnitAction.capture);

          await cubit.aimAt(const AimPoint(relicId: 'relic-1'));
          final pending = cubit.state.pendingAction!;
          expect(
            pending.order,
            const Capture(unitId: 'u-1', relicId: 'relic-1'),
          );
          expect(pending.isAllowed, isTrue);
          expect(host.orders, isEmpty);
          await cubit.confirm();

          expect(host.orders, [
            const Capture(unitId: 'u-1', relicId: 'relic-1'),
          ]);
          expect(cubit.state.notice?.order, 'capture');
        },
      );

      test(
        'RELIC-05 a relic that is out of reach is previewed refused',
        () async {
          await play(_view(relics: [relicAt(900, 900)]));
          await choose('u-1', UnitAction.capture);

          await cubit.aimAt(const AimPoint(relicId: 'relic-1'));
          await cubit.confirm();

          expect(host.orders, isEmpty);
          expect(cubit.state.notice?.refusal, 'outside_radius');
        },
      );

      test('RELIC-24 Push: the own team relic within the radius', () async {
        await play(_view(relics: [relicAt(110, 105, owner: 'blue')]));
        await choose('u-1', UnitAction.push);

        await cubit.aimAt(const AimPoint(relicId: 'relic-1'));
        await cubit.confirm();

        expect(host.orders, [const Push(unitId: 'u-1', relicId: 'relic-1')]);
      });

      test('a relic the view does not hold is no target', () async {
        await play();
        await choose('u-1', UnitAction.capture);

        await cubit.aimAt(const AimPoint(relicId: 'relic-9'));
        await cubit.aimAt(const AimPoint(place: Position(11000, 10500, 0)));

        expect(cubit.state.pendingAction, isNull);
      });

      test('UNIT-35 Heal and UNIT-33 Repair go to a friend', () async {
        await play();
        await choose('m-1', UnitAction.heal);
        await cubit.aimAt(const AimPoint(unitId: 'u-1'));
        await cubit.confirm();
        await choose('e-1', UnitAction.repair);
        await cubit.aimAt(const AimPoint(unitId: 'u-1'));
        await cubit.confirm();

        expect(host.orders, [
          const Heal(unitId: 'm-1', targetId: 'u-1'),
          const Repair(unitId: 'e-1', targetId: 'u-1'),
        ]);
      });

      test(
        'UNIT-35 a heal of an enemy is previewed refused and not sent',
        () async {
          // An enemy within the medic's heal_range_m (HQ-50).
          await play(_view(extra: [redUnit('x-2', x: 120)]));
          await choose('m-1', UnitAction.heal);

          await cubit.aimAt(const AimPoint(unitId: 'x-2'));
          await cubit.confirm();

          expect(host.orders, isEmpty);
          expect(cubit.state.notice?.refusal, 'target_not_friendly');
        },
      );

      test(
        'UNIT-34 Observe has nothing to aim: it only wants confirming',
        () async {
          await play();
          await choose('s-1', UnitAction.observe);

          expect(
            cubit.state.pendingAction!.order,
            const Observe(unitId: 's-1'),
          );
          expect(host.orders, isEmpty);
          await cubit.confirm();

          expect(host.orders, [const Observe(unitId: 's-1')]);
          expect(cubit.state.aiming, isNull);
        },
      );

      test(
        'UNIT-33 Build is off: choosing what to build comes later',
        () async {
          await play();
          cubit.select('e-1');

          await cubit.chooseAction(UnitAction.build);

          expect(cubit.state.aiming, isNull);
          expect(cubit.state.notice?.refusal, 'build_later');
          expect(host.orders, isEmpty);
        },
      );
    });

    group('the place menu', () {
      test('M7.17 the place menu lists the actions possible there', () async {
        await play();
        cubit.select('u-1');

        final options = placeOptionsOf(
          cubit,
          const Position(11000, 10500, 0),
          unitAt: cubit.state.units['m-1'],
          relicAt: cubit.state.relics.single,
        );

        expect(options.map((option) => option.action), [
          UnitAction.move,
          UnitAction.capture,
          UnitAction.push,
        ]);
        expect(options.first.isOn, isTrue);
        // Not the team's relic: pushing it is refused, and says so.
        expect(options.last.refusal, 'not_owner');
        // The menu knows where it was opened and the ground there.
        expect(cubit.state.placeAt, const Position(11000, 10500, 0));
        expect(cubit.state.placeTerrain, isNotNull);

        cubit.closePlaceMenu();

        expect(cubit.state.placeAt, isNull);
        expect(cubit.state.placeTerrain, isNull);
      });

      test('M7.17 the menu of the mortar offers Pound with its cost', () async {
        await play();
        cubit.select('g-1');

        final options = placeOptionsOf(cubit, const Position(30000, 10500, 0));

        expect(
          options.map((option) => option.action),
          contains(UnitAction.pound),
        );
        expect(
          options.firstWhere((o) => o.action == UnitAction.pound).costAp,
          isNotNull,
        );
      });

      test('M7.17 taking a line aims it there, ready to confirm', () async {
        await play();
        cubit.select('g-1');
        const there = Position(30000, 10500, 0);
        final pound = placeOptionsOf(
          cubit,
          there,
        ).firstWhere((option) => option.action == UnitAction.pound);

        await cubit.choosePlaceOption(pound);

        expect(cubit.state.aiming, UnitAction.pound);
        expect(
          cubit.state.pendingAction!.order,
          const FireAtPosition(unitId: 'g-1', target: there),
        );
        expect(host.orders, isEmpty);
      });

      test('M7.17 a line that is off does nothing', () async {
        await play();
        cubit.select('u-1');
        final noRelic = placeOptionsOf(
          cubit,
          const Position(30000, 10500, 0),
        ).firstWhere((option) => option.action == UnitAction.capture);

        await cubit.choosePlaceOption(noRelic);

        expect(noRelic.refusal, noRelicHereCode);
        expect(cubit.state.aiming, isNull);
        expect(cubit.state.pendingAction, isNull);
      });

      test(
        'M7.17 there is no menu without a unit or before the battle',
        () async {
          host = FakeHost(view: _view());
          cubit = realCubit(host);
          expect(placeOptionsOf(cubit, const Position(0, 0, 0)), isEmpty);

          await play();
          expect(placeOptionsOf(cubit, const Position(0, 0, 0)), isEmpty);
        },
      );
    });

    group('the cost under the pointer', () {
      test(
        'M7.17 a move shows its cost and its length where the pointer is',
        () async {
          await play();
          await choose('u-1', UnitAction.move);

          final hint = hintAt(
            cubit,
            const AimPoint(place: Position(12000, 10500, 0)),
          );

          // The test planner walks one 10 m step.
          expect(hint, const AimHint(costAp: 10, distanceM: 10));
          expect(cubit.state.pendingMove, isNull);
          expect(host.orders, isEmpty);
        },
      );

      test('COMBAT-06 a move beyond the AP shows its cost and why it is '
          'refused', () async {
        await play(_view(units: [ownUnit('u-1', x: 105, y: 105, ap: 5)]));
        await choose('u-1', UnitAction.move);

        final hint = hintAt(
          cubit,
          const AimPoint(place: Position(12000, 10500, 0)),
        );

        expect(hint?.refusal, 'not_enough_ap');
        expect(hint?.costAp, 10);
      });

      test('M7.17 a shot shows the type of the unit under the pointer, how '
          'far it is and what it costs', () async {
        await play();
        await choose('u-1', UnitAction.fire);

        final hint = hintAt(cubit, const AimPoint(unitId: 'x-1'));

        expect(hint?.targetType, 'soldier');
        expect(hint?.distanceM, 20);
        expect(hint?.costAp, isNotNull);
        expect(hint?.refusal, isNull);
        // Nothing is prepared by a hover.
        expect(cubit.state.pendingAction, isNull);
      });

      test('M7.17 there is no hint for what the action cannot be aimed at, '
          'or when nothing is aimed', () async {
        await play();
        cubit.select('u-1');
        expect(
          hintAt(cubit, const AimPoint(unitId: 'x-1')),
          isNull,
          reason: 'no action chosen',
        );

        await cubit.chooseAction(UnitAction.fire);
        expect(hintAt(cubit, const AimPoint(unitId: 'm-1')), isNull);
        expect(
          hintAt(cubit, const AimPoint(place: Position(12000, 10500, 0))),
          isNull,
        );

        cubit.escape();
        await cubit.chooseAction(UnitAction.move);
        expect(hintAt(cubit, const AimPoint(unitId: 'x-1')), isNull);
      });

      test('a move the client cannot plan has no hint', () async {
        host = FakeHost(view: _view());
        cubit = realCubit(host)..start();
        await pumpEventQueue(times: 500);
        await choose('u-1', UnitAction.move);

        expect(
          hintAt(cubit, const AimPoint(place: Position(12000, 10500, 0))),
          isNull,
        );
      });

      test('no hint before the battle', () {
        host = FakeHost(view: _view());
        cubit = realCubit(host);

        expect(hintAt(cubit, const AimPoint()), isNull);
      });
    });

    group('the overlay', () {
      test('decision 237 the aiming shows no unseen target', () async {
        // The view holds the rifleman and one seen enemy: an enemy out of
        // sight is not in it, so nothing can name it.
        await play();
        await choose('u-1', UnitAction.fire);

        final overlay = cubit.state.aimOverlay!;

        expect(overlay.targets.map((target) => target.id), ['x-1']);
        expect(
          overlay.targets.every(
            (target) => cubit.state.units.containsKey(target.id),
          ),
          isTrue,
        );
      });

      test('M7.17 the overlay follows the aiming and ends with it', () async {
        await play();
        cubit.select('u-1');
        expect(cubit.state.aimOverlay, isNull);

        await cubit.chooseAction(UnitAction.move);
        expect(cubit.state.aimOverlay!.reachM, 30);

        cubit.escape();
        expect(cubit.state.aimOverlay, isNull);
      });
    });

    group('the log', () {
      test(
        'decision 237 an aiming and a prepared order name no unit',
        () async {
          await play();
          await choose('u-1', UnitAction.capture);
          await cubit.aimAt(const AimPoint(relicId: 'relic-1'));
          await cubit.confirm();

          final lines = log.lines;
          expect(lines, contains('INFO aiming capture'));
          expect(lines, contains('INFO order capture prepared'));
          expect(lines, contains('INFO order capture sent'));
          expect(
            log.texts.join('\n'),
            allOf(
              isNot(contains('u-1')),
              isNot(contains('relic-1')),
              isNot(contains('10500')),
            ),
          );
        },
      );
    });
  });
}
