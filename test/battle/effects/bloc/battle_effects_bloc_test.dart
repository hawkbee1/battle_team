import 'dart:async';

import 'package:battle_team/battle/battle.dart';
import 'package:battle_team/battle/effects/bloc/battle_effects_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../../../helpers/fake_host.dart';
import '../../../helpers/mocks.dart';
import '../../../helpers/real_battle.dart';

void main() {
  group(BattleEffectsBloc, () {
    test('starts with nothing to draw or play', () {
      final effects = BattleEffectsBloc(repository: MockBattleRepository());
      addTearDown(effects.close);

      expect(effects.state, equals(const BattleEffectsState()));
    });

    group(BattleEffectsSubscriptionRequested, () {
      test('M7.5 M7.14 announces the shots and the sounds of a recorded '
          'stream, each update that brings some a state of its own', () async {
        final battle = realBattleBloc(FakeHost.recorded('clear_s-1'));
        addTearDown(battle.close);
        final effects = realEffectsBloc(battle);
        addTearDown(effects.close);
        final states = <BattleEffectsState>[];
        final subscription = effects.stream.listen(states.add);
        addTearDown(subscription.cancel);
        await pumpEventQueue();

        await battle.run(const BattleSubscriptionRequested());
        await pumpEventQueue(times: 500);

        expect(states, isNotEmpty);
        expect(
          states.map((state) => state.sequence),
          equals([for (var i = 1; i <= states.length; i++) i]),
        );
        for (final state in states) {
          expect(
            state.shots.isNotEmpty || state.sounds.isNotEmpty,
            isTrue,
            reason: 'an update with no effect is no state',
          );
        }
      });

      test('stops following the host when closed', () async {
        final repository = MockBattleRepository();
        final updates = StreamController<HostUpdate>.broadcast();
        addTearDown(updates.close);
        when(() => repository.updates).thenAnswer((_) => updates.stream);
        final effects = BattleEffectsBloc(repository: repository)
          ..add(const BattleEffectsSubscriptionRequested());
        await pumpEventQueue();
        expect(updates.hasListener, isTrue);

        await effects.close();

        expect(updates.hasListener, isFalse);
      });
    });
  });

  group(BattleEffectsState, () {
    test('the same effects twice are two states', () {
      expect(
        const BattleEffectsState(sequence: 1),
        isNot(equals(const BattleEffectsState(sequence: 2))),
      );
    });
  });
}
