// Events made at run time, not as constants: their equality is what
// mocked blocs are verified with.
// ignore_for_file: prefer_const_constructors

import 'package:battle_team/battle/effects/bloc/battle_effects_bloc.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group(BattleEffectsEvent, () {
    test(
      'BattleEffectsSubscriptionRequested equals another with what it holds',
      () {
        expect(
          BattleEffectsSubscriptionRequested(),
          equals(BattleEffectsSubscriptionRequested()),
        );
      },
    );
  });
}
