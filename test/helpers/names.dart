import 'package:battle_team/names/names.dart';
import 'package:bloc_test/bloc_test.dart';
import 'package:mocktail/mocktail.dart';

import 'mocks.dart';

/// A names cubit that holds [names] and never changes: drawn names only,
/// unless a test gives some.
MockNamesCubit namesCubit([BattleNames names = const BattleNames()]) {
  final cubit = MockNamesCubit();
  whenListen(
    cubit,
    const Stream<NamesState>.empty(),
    initialState: NamesState(names: names),
  );
  return cubit;
}

/// A names repository whose battles have no names given: every name drawn.
MockNamesRepository namesRepository() {
  final repository = MockNamesRepository();
  when(() => repository.namesOf(any()))
      .thenAnswer((_) async => const BattleNames());
  return repository;
}
