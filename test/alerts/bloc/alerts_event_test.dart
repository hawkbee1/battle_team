// Events made at run time, not as constants: their equality is what
// mocked blocs are verified with.
// ignore_for_file: prefer_const_constructors

import 'package:battle_team/alerts/bloc/alerts_bloc.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group(AlertsEvent, () {
    test('AlertsSubscriptionRequested equals another with what it holds', () {
      expect(
        AlertsSubscriptionRequested(),
        equals(AlertsSubscriptionRequested()),
      );
    });
    test('AlertsBannerDismissed equals another with what it holds', () {
      expect(AlertsBannerDismissed(1), equals(AlertsBannerDismissed(1)));
      expect(AlertsBannerDismissed(1), isNot(equals(AlertsBannerDismissed(2))));
    });
  });
}
