// Events made at run time, not as constants: their equality is what
// mocked blocs are verified with.
// ignore_for_file: prefer_const_constructors

import 'package:battle_team/fog/bloc/fog_bloc.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group(FogEvent, () {
    test('FogSubscriptionRequested equals another with what it holds', () {
      expect(FogSubscriptionRequested(), equals(FogSubscriptionRequested()));
    });
  });
}
