import 'package:battle_team/names/names.dart';
import 'package:bloc_test/bloc_test.dart';
import 'package:mocktail/mocktail.dart';

class _MockNamesCubit extends MockCubit<NamesState> implements NamesCubit;

class _MockNamesRepository extends Mock implements NamesRepository;

/// A names cubit that holds [names] and never changes: drawn names only,
/// unless a test gives some.
NamesCubit namesCubit([BattleNames names = const BattleNames()]) {
  final cubit = _MockNamesCubit();
  whenListen(
    cubit,
    const Stream<NamesState>.empty(),
    initialState: NamesState(names: names),
  );
  return cubit;
}

/// A names repository whose battles hold [names]: none given by default,
/// so every name is drawn. A mock: a test may verify what it was asked.
NamesRepository namesRepository([BattleNames names = const BattleNames()]) {
  final repository = _MockNamesRepository();
  when(() => repository.namesOf(any())).thenAnswer((_) async => names);
  return repository;
}
