import 'dart:async';

import 'package:battle_client/battle_client.dart';
import 'package:battle_protocol/battle_protocol.dart';
import 'package:battle_team/battle/battle.dart';
import 'package:battle_team/share/cubit/share_cubit.dart';
import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../../helpers/fake_host.dart';
import '../../helpers/mocks.dart';
import '../../helpers/pre_check.dart';

const _sharing = RosterSharing(radiusM: 10, unitFeePerLevel: 10);

/// The green section's commander, blue's teammate, [metres] east of the
/// blue commander.
UnitView _receiver({double metres = 8}) => UnitView(
  unitId: 'c-green',
  unitType: 'commander',
  sectionId: 's-green',
  team: 'blue',
  hp: 200,
  maxHp: 200,
  position: Position(50500 + (metres * 100).round(), 5500, 3000),
  level: 1,
);

/// A blue soldier of level [level], on the field.
UnitView _soldier({int level = 2}) => UnitView(
  unitId: 'u-1',
  unitType: 'soldier',
  sectionId: 's-blue',
  team: 'blue',
  hp: 100,
  maxHp: 100,
  position: const Position(50600, 5500, 3000),
  weapon: 'rifle',
  level: level,
  private: blueRifleman.private,
);

BattleSnapshot _snapshot({double metres = 8, int money = 500}) =>
    BattleSnapshot(
      units: {
        'c-1': blueCommander,
        'u-1': _soldier(),
        'c-green': _receiver(metres: metres),
      },
      relics: const [],
      section: SectionPrivate(money: money, xp: 0),
      roster: const Roster(units: [], weapons: [], sharing: _sharing),
      team: 'blue',
      sectionId: 's-blue',
    );

void main() {
  setUpAll(registerBattleFallbackValues);

  group(ShareCubit, () {
    late MockBattleRepository repository;
    late StreamController<BattleSnapshot> snapshots;

    ShareCubit build() =>
        ShareCubit(repository: repository, preCheck: testPreCheck())..start();

    setUp(() {
      repository = MockBattleRepository();
      snapshots = StreamController<BattleSnapshot>.broadcast(sync: true);
      when(() => repository.snapshots).thenAnswer((_) => snapshots.stream);
      when(() => repository.send(any())).thenAnswer((_) async => null);
    });

    tearDown(() => snapshots.close());

    /// Sees [snapshot], else the default one, and opens toward green.
    void open(ShareCubit cubit, [BattleSnapshot? snapshot]) {
      snapshots.add(snapshot ?? _snapshot());
      cubit.open('c-green');
    }

    blocTest<ShareCubit, ShareState>(
      'decision 270 follows the view and lists the units but the commander, '
      'each with its fee',
      build: build,
      act: open,
      verify: (cubit) {
        final state = cubit.state;
        expect(state.sharing, equals(_sharing));
        expect(state.receiver, equals(_receiver()));
        expect(state.unitChecks, equals({'u-1': const PreCheckPassed()}));
        expect(state.fees, equals({'u-1': 20}));
      },
    );

    blocTest<ShareCubit, ShareState>(
      'ECO-23 sends a unit to the receiver and shows the answer',
      build: build,
      act: (cubit) async {
        open(cubit);
        await cubit.sendUnit('u-1');
      },
      verify: (cubit) {
        verify(
          () => repository.send(
            const SendUnit(unitId: 'u-1', toSectionId: 's-green'),
          ),
        ).called(1);
        expect(
          cubit.state.notice,
          equals(const ShareNotice(order: 'send_unit', item: 'u-1')),
        );
      },
    );

    blocTest<ShareCubit, ShareState>(
      'a unit to a commander out of reach is not sent',
      build: build,
      act: (cubit) async {
        open(cubit, _snapshot(metres: 20));
        await cubit.sendUnit('u-1');
      },
      verify: (cubit) {
        verifyNever(() => repository.send(any()));
        expect(
          cubit.state.notice,
          equals(
            const ShareNotice(
              order: 'send_unit',
              item: 'u-1',
              refusal: 'too_far',
            ),
          ),
        );
      },
    );

    blocTest<ShareCubit, ShareState>(
      "ECO-25 shows the host's refusal",
      setUp: () =>
          when(() => repository.send(any())).thenAnswer((_) async => 'no_room'),
      build: build,
      act: (cubit) async {
        open(cubit);
        await cubit.sendUnit('u-1');
      },
      verify: (cubit) => expect(cubit.state.notice?.refusal, equals('no_room')),
    );

    blocTest<ShareCubit, ShareState>(
      'ECO-08 sends money to the receiver',
      build: build,
      act: (cubit) async {
        open(cubit);
        await cubit.sendMoney(120);
      },
      verify: (cubit) {
        verify(
          () => repository.send(
            const TransferMoney(toSectionId: 's-green', amount: 120),
          ),
        ).called(1);
        expect(
          cubit.state.notice,
          equals(const ShareNotice(order: 'transfer_money', item: '120')),
        );
      },
    );

    blocTest<ShareCubit, ShareState>(
      'no amount, or more than the section has, is not sent',
      build: build,
      act: (cubit) async {
        open(cubit, _snapshot(money: 50));
        await cubit.sendMoney(0);
        await cubit.sendMoney(60);
      },
      verify: (cubit) {
        verifyNever(() => repository.send(any()));
        expect(cubit.state.notice?.refusal, equals('not_enough_money'));
      },
    );

    blocTest<ShareCubit, ShareState>(
      'sends nothing before it is opened',
      build: build,
      act: (cubit) async {
        snapshots.add(_snapshot());
        await cubit.sendUnit('u-1');
        await cubit.sendMoney(10);
      },
      verify: (cubit) => verifyNever(() => repository.send(any())),
    );
  });
}
