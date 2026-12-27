// Events made at run time, not as constants: their equality is what
// mocked blocs are verified with.
// ignore_for_file: prefer_const_constructors

import 'package:battle_team/authentication/authentication.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group(AuthenticationEvent, () {
    test(
      'AuthenticationSubscriptionRequested equals another with what it holds',
      () {
        expect(
          AuthenticationSubscriptionRequested(),
          equals(AuthenticationSubscriptionRequested()),
        );
      },
    );
    test(
      'AuthenticationRestoreRequested equals another with what it holds',
      () {
        expect(
          AuthenticationRestoreRequested(),
          equals(AuthenticationRestoreRequested()),
        );
      },
    );
    test('AuthenticationLogOutRequested equals another with what it holds', () {
      expect(
        AuthenticationLogOutRequested(),
        equals(AuthenticationLogOutRequested()),
      );
    });
  });
}
