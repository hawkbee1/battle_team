// Events made at run time, not as constants: their equality is what
// mocked blocs are verified with.
// ignore_for_file: prefer_const_constructors

import 'package:battle_team/storage/bloc/storage_bloc.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group(StorageEvent, () {
    test('StorageSubscriptionRequested equals another with what it holds', () {
      expect(
        StorageSubscriptionRequested(),
        equals(StorageSubscriptionRequested()),
      );
    });
    test('StorageTicked equals another with what it holds', () {
      expect(StorageTicked(), equals(StorageTicked()));
    });
    test('StorageStoreRequested equals another with what it holds', () {
      expect(
        StorageStoreRequested('u-1'),
        equals(StorageStoreRequested('u-1')),
      );
      expect(
        StorageStoreRequested('u-1'),
        isNot(equals(StorageStoreRequested('u-2'))),
      );
    });
    test('StorageDeployRequested equals another with what it holds', () {
      expect(
        StorageDeployRequested('s-1'),
        equals(StorageDeployRequested('s-1')),
      );
      expect(
        StorageDeployRequested('s-1'),
        isNot(equals(StorageDeployRequested('s-2'))),
      );
    });
  });
}
