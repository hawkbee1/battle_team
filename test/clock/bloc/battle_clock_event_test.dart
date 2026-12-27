// Events made at run time, not as constants: their equality is what
// mocked blocs are verified with.
// ignore_for_file: prefer_const_constructors

import 'package:battle_team/clock/bloc/battle_clock_bloc.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group(BattleClockEvent, () {
    test('BattleClockStarted equals another with what it holds', () {
      expect(BattleClockStarted(), equals(BattleClockStarted()));
    });
    test('BattleClockTicked equals another with what it holds', () {
      expect(BattleClockTicked(), equals(BattleClockTicked()));
    });
  });
}
