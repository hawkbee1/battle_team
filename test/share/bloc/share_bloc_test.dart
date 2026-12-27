import 'dart:async';

import 'package:battle_client/battle_client.dart';
import 'package:battle_protocol/battle_protocol.dart';
import 'package:battle_team/battle/battle.dart';
import 'package:battle_team/share/bloc/share_bloc.dart';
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
  group(ShareBloc, () {
    setUpAll(registerBattleFallbackValues);

    late MockBattleRepository repository;
    late StreamController<BattleSnapshot> snapshots;

    ShareBloc build() =>
        ShareBloc(repository: repository, preCheck: testPreCheck());

    setUp(() {
      repository = MockBattleRepository();
      snapshots = StreamController<BattleSnapshot>.broadcast(sync: true);
      when(() => repository.snapshots).thenAnswer((_) => snapshots.stream);
      when(() => repository.send(any())).thenAnswer((_) async => null);
    });

    tearDown(() => snapshots.close());

    /// Follows the view and sees [snapshot], else the default one.
    Future<void> follow(ShareBloc bloc, [BattleSnapshot? snapshot]) async {
      bloc.add(const ShareSubscriptionRequested());
      await pumpEventQueue();
      snapshots.add(snapshot ?? _snapshot());
    }

    /// Follows the view, sees [snapshot], and opens toward green.
    Future<void> open(ShareBloc bloc, [BattleSnapshot? snapshot]) async {
      await follow(bloc, snapshot);
      bloc.add(const ShareOpened('c-green'));
      await pumpEventQueue();
    }

    /// Adds [event] and lets it run.
    Future<void> run(ShareBloc bloc, ShareEvent event) async {
      bloc.add(event);
      await pumpEventQueue();
    }

    group(ShareOpened, () {
      blocTest<ShareBloc, ShareState>(
        'decision 270 follows the view and lists the units but the commander, '
        'each with its fee',
        build: build,
        act: open,
        verify: (bloc) {
          final state = bloc.state;
          expect(state.sharing, equals(_sharing));
          expect(state.receiver, equals(_receiver()));
          expect(state.unitChecks, equals({'u-1': const PreCheckPassed()}));
          expect(state.fees, equals({'u-1': 20}));
        },
      );

      blocTest<ShareBloc, ShareState>(
        'clears the amount typed',
        build: build,
        act: (bloc) async {
          await open(bloc);
          await run(bloc, const ShareAmountChanged('120'));
          await run(bloc, const ShareOpened('c-green'));
        },
        verify: (bloc) =>
            expect(bloc.state.amount, equals(const ShareAmount.pure())),
      );
    });

    group(ShareUnitSendRequested, () {
      blocTest<ShareBloc, ShareState>(
        'ECO-23 sends a unit to the receiver and shows the answer',
        build: build,
        act: (bloc) async {
          await open(bloc);
          await run(bloc, const ShareUnitSendRequested('u-1'));
        },
        verify: (bloc) {
          verify(
            () => repository.send(
              const SendUnit(unitId: 'u-1', toSectionId: 's-green'),
            ),
          ).called(1);
          expect(
            bloc.state.notice,
            equals(const ShareNotice(order: 'send_unit', item: 'u-1')),
          );
        },
      );

      blocTest<ShareBloc, ShareState>(
        'a unit to a commander out of reach is not sent',
        build: build,
        act: (bloc) async {
          await open(bloc, _snapshot(metres: 20));
          await run(bloc, const ShareUnitSendRequested('u-1'));
        },
        verify: (bloc) {
          verifyNever(() => repository.send(any()));
          expect(
            bloc.state.notice,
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

      blocTest<ShareBloc, ShareState>(
        "ECO-25 shows the host's refusal",
        setUp: () =>
            when(() => repository.send(any()))
                .thenAnswer((_) async => 'no_room'),
        build: build,
        act: (bloc) async {
          await open(bloc);
          await run(bloc, const ShareUnitSendRequested('u-1'));
        },
        verify: (bloc) => expect(bloc.state.notice?.refusal, equals('no_room')),
      );

      blocTest<ShareBloc, ShareState>(
        'sends nothing before it is opened',
        build: build,
        act: (bloc) async {
          await follow(bloc);
          await run(bloc, const ShareUnitSendRequested('u-1'));
        },
        verify: (_) => verifyNever(() => repository.send(any())),
      );
    });

    group(ShareAmountChanged, () {
      blocTest<ShareBloc, ShareState>(
        'holds the amount typed',
        build: build,
        act: (bloc) async {
          await open(bloc);
          await run(bloc, const ShareAmountChanged('120'));
        },
        verify: (bloc) =>
            expect(bloc.state.amount, equals(const ShareAmount.dirty('120'))),
      );
    });

    group(ShareMoneySendRequested, () {
      blocTest<ShareBloc, ShareState>(
        'ECO-08 sends money to the receiver',
        build: build,
        act: (bloc) async {
          await open(bloc);
          await run(bloc, const ShareAmountChanged('120'));
          await run(bloc, const ShareMoneySendRequested());
        },
        verify: (bloc) {
          verify(
            () => repository.send(
              const TransferMoney(toSectionId: 's-green', amount: 120),
            ),
          ).called(1);
          expect(
            bloc.state.notice,
            equals(const ShareNotice(order: 'transfer_money', item: '120')),
          );
        },
      );

      blocTest<ShareBloc, ShareState>(
        'an amount that is not valid is not sent, nor checked',
        build: build,
        act: (bloc) async {
          await open(bloc, _snapshot(money: 50));
          for (final typed in ['', '0', '1234567890']) {
            await run(bloc, ShareAmountChanged(typed));
            await run(bloc, const ShareMoneySendRequested());
          }
        },
        verify: (bloc) {
          verifyNever(() => repository.send(any()));
          expect(bloc.state.notice, isNull);
        },
      );

      blocTest<ShareBloc, ShareState>(
        'more than the section has is not sent',
        build: build,
        act: (bloc) async {
          await open(bloc, _snapshot(money: 50));
          await run(bloc, const ShareAmountChanged('60'));
          await run(bloc, const ShareMoneySendRequested());
        },
        verify: (bloc) {
          verifyNever(() => repository.send(any()));
          expect(bloc.state.notice?.refusal, equals('not_enough_money'));
        },
      );

      blocTest<ShareBloc, ShareState>(
        'sends nothing before it is opened',
        build: build,
        act: (bloc) async {
          await follow(bloc);
          await run(bloc, const ShareAmountChanged('10'));
          await run(bloc, const ShareMoneySendRequested());
        },
        verify: (_) => verifyNever(() => repository.send(any())),
      );
    });

    test('stops following the view when closed', () async {
      final bloc = build();
      await follow(bloc);

      await bloc.close();

      expect(snapshots.hasListener, isFalse);
    });
  });
}
