import 'dart:async';

import 'package:battle_team/battle/battle.dart';
import 'package:battle_team/shop/bloc/shop_bloc.dart';
import 'package:mocktail/mocktail.dart';

import 'mocks.dart';
import 'pre_check.dart';

/// A shop cubit over a mocked repository, at battle time [time], that follows
/// [snapshots]; its orders are accepted; the caller closes it.
ShopBloc shopBloc(
  Stream<BattleSnapshot> snapshots, {
  MockBattleRepository? repository,
  Duration? time = const Duration(hours: 1),
}) {
  registerBattleFallbackValues();
  final repo = repository ?? MockBattleRepository();
  when(() => repo.snapshots).thenAnswer((_) => snapshots);
  when(() => repo.battleTime).thenReturn(time);
  when(() => repo.send(any())).thenAnswer((_) async => null);
  return ShopBloc(repository: repo, preCheck: testPreCheck())
    ..add(const ShopSubscriptionRequested());
}
