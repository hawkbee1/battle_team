// Events made at run time, not as constants: their equality is what
// mocked blocs are verified with.
// ignore_for_file: prefer_const_constructors

import 'package:battle_team/share/bloc/share_bloc.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group(ShareEvent, () {
    test('ShareSubscriptionRequested equals another with what it holds', () {
      expect(
        ShareSubscriptionRequested(),
        equals(ShareSubscriptionRequested()),
      );
    });
    test('ShareOpened equals another with what it holds', () {
      expect(ShareOpened('c-1'), equals(ShareOpened('c-1')));
      expect(ShareOpened('c-1'), isNot(equals(ShareOpened('c-2'))));
    });
    test('ShareAmountChanged equals another with what it holds', () {
      expect(ShareAmountChanged('1'), equals(ShareAmountChanged('1')));
      expect(ShareAmountChanged('1'), isNot(equals(ShareAmountChanged('2'))));
    });
    test('ShareUnitSendRequested equals another with what it holds', () {
      expect(
        ShareUnitSendRequested('u-1'),
        equals(ShareUnitSendRequested('u-1')),
      );
      expect(
        ShareUnitSendRequested('u-1'),
        isNot(equals(ShareUnitSendRequested('u-2'))),
      );
    });
    test('ShareMoneySendRequested equals another with what it holds', () {
      expect(ShareMoneySendRequested(), equals(ShareMoneySendRequested()));
    });
  });
}
