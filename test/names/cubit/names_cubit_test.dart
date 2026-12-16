import 'package:battle_team/names/names.dart';
import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../../helpers/helpers.dart';

void main() {
  group(NamesCubit, () {
    late MockNamesRepository repository;

    const given = BattleNames({'s-1': SectionNames(name: 'Blue One')});

    setUp(() => repository = MockNamesRepository());

    NamesCubit build() => NamesCubit(repository: repository, battleId: 'b-1');

    test('starts with drawn names only', () {
      expect(build().state, equals(const NamesState()));
    });

    blocTest<NamesCubit, NamesState>(
      'UNIT-45, UNIT-46 load reads the names given in the battle',
      setUp: () =>
          when(() => repository.namesOf('b-1')).thenAnswer((_) async => given),
      build: build,
      act: (cubit) => cubit.load(),
      expect: () => [const NamesState(names: given)],
    );

    blocTest<NamesCubit, NamesState>(
      'a failed load keeps the names it had and says why',
      setUp: () =>
          when(() => repository.namesOf('b-1'))
              .thenThrow(const NamesFailure(NamesFailureReason.unreachable)),
      build: build,
      seed: () => const NamesState(names: given),
      act: (cubit) => cubit.load(),
      expect: () => [
        const NamesState(names: given, failure: NamesFailureReason.unreachable),
      ],
    );

    blocTest<NamesCubit, NamesState>(
      "UNIT-45 rename gives a unit its name and keeps the other sections'",
      setUp: () => when(
        () =>
            repository.rename(sectionId: 's-2', unitId: 'u-1', name: 'Big Joe'),
      ).thenAnswer((_) async => const SectionNames(units: {'u-1': 'Big Joe'})),
      build: build,
      seed: () => const NamesState(names: given),
      act: (cubit) =>
          cubit.rename(sectionId: 's-2', unitId: 'u-1', name: 'Big Joe'),
      expect: () => [
        const NamesState(
          names: BattleNames({
            's-1': SectionNames(name: 'Blue One'),
            's-2': SectionNames(units: {'u-1': 'Big Joe'}),
          }),
        ),
      ],
    );

    blocTest<NamesCubit, NamesState>(
      'a rename after a failure clears it',
      setUp: () =>
          when(() => repository.rename(sectionId: 's-1', name: 'Blue Two'))
              .thenAnswer((_) async => const SectionNames(name: 'Blue Two')),
      build: build,
      seed: () =>
          const NamesState(names: given, failure: NamesFailureReason.other),
      act: (cubit) => cubit.rename(sectionId: 's-1', name: 'Blue Two'),
      expect: () => [
        const NamesState(
          names: BattleNames({'s-1': SectionNames(name: 'Blue Two')}),
        ),
      ],
    );

    blocTest<NamesCubit, NamesState>(
      'Q-UNIT-34 a refused rename keeps the names and says why',
      setUp: () =>
          when(() => repository.rename(sectionId: 's-1', name: 'x'))
              .thenThrow(const NamesFailure(NamesFailureReason.badName)),
      build: build,
      seed: () => const NamesState(names: given),
      act: (cubit) => cubit.rename(sectionId: 's-1', name: 'x'),
      expect: () => [
        const NamesState(names: given, failure: NamesFailureReason.badName),
      ],
    );
  });
}
