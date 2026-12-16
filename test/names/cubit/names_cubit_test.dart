import 'dart:async';

import 'package:battle_team/names/names.dart';
import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../../helpers/helpers.dart';

class _MockNamesRepository extends Mock implements NamesRepository;

void main() {
  group(NamesCubit, () {
    late _MockNamesRepository repository;
    late LogCapture log;

    const given = BattleNames({'s-1': SectionNames(name: 'Blue One')});

    setUp(() {
      repository = _MockNamesRepository();
      log = LogCapture();
    });

    tearDown(() => log.cancel());

    NamesCubit build() => NamesCubit(repository: repository, battleId: 'b-1');

    test('starts with drawn names only', () {
      expect(build().state, equals(const NamesState()));
    });

    group('load', () {
      blocTest<NamesCubit, NamesState>(
        'UNIT-45, UNIT-46 reads the names given in the battle',
        setUp: () =>
            when(() => repository.namesOf('b-1'))
                .thenAnswer((_) async => given),
        build: build,
        act: (cubit) => cubit.load(),
        expect: () => [const NamesState(names: given)],
      );

      blocTest<NamesCubit, NamesState>(
        'a failure keeps the names it had, says why and logs it',
        setUp: () =>
            when(() => repository.namesOf('b-1'))
                .thenThrow(const NamesFailure(NamesFailureReason.unreachable)),
        build: build,
        seed: () => const NamesState(names: given),
        act: (cubit) => cubit.load(),
        expect: () => [
          const NamesState(
            names: given,
            failure: NamesFailureReason.unreachable,
          ),
        ],
        errors: () => [isA<NamesFailure>()],
        verify: (_) => expect(
          log.lines,
          contains('WARNING names not loaded: unreachable'),
        ),
      );

      test('a cubit closed before the answer emits nothing', () async {
        final answer = Completer<BattleNames>();
        when(() => repository.namesOf('b-1')).thenAnswer((_) => answer.future);
        final cubit = build();

        final loading = cubit.load();
        await cubit.close();
        answer.complete(given);

        await expectLater(loading, completes);
        expect(cubit.state, equals(const NamesState()));
      });

      test('a cubit closed before a failure emits nothing', () async {
        final answer = Completer<BattleNames>();
        when(() => repository.namesOf('b-1')).thenAnswer((_) => answer.future);
        final cubit = build();

        final loading = cubit.load();
        await cubit.close();
        answer.completeError(const NamesFailure(NamesFailureReason.other));

        await expectLater(loading, completes);
        expect(cubit.state, equals(const NamesState()));
      });
    });

    group('rename', () {
      blocTest<NamesCubit, NamesState>(
        "UNIT-45 gives a unit its name and keeps the other sections'",
        setUp: () =>
            when(
              () => repository.rename(
                sectionId: 's-2',
                unitId: 'u-1',
                name: 'Big Joe',
              ),
            ).thenAnswer(
              (_) async => const SectionNames(units: {'u-1': 'Big Joe'}),
            ),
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
        'clears the last failure first',
        setUp: () =>
            when(() => repository.rename(sectionId: 's-1', name: 'Blue Two'))
                .thenAnswer((_) async => const SectionNames(name: 'Blue Two')),
        build: build,
        seed: () =>
            const NamesState(names: given, failure: NamesFailureReason.other),
        act: (cubit) => cubit.rename(sectionId: 's-1', name: 'Blue Two'),
        expect: () => [
          const NamesState(names: given),
          const NamesState(
            names: BattleNames({'s-1': SectionNames(name: 'Blue Two')}),
          ),
        ],
      );

      blocTest<NamesCubit, NamesState>(
        'Q-UNIT-34 a refusal keeps the names, says why and logs it',
        setUp: () =>
            when(() => repository.rename(sectionId: 's-1', name: 'x'))
                .thenThrow(const NamesFailure(NamesFailureReason.badName)),
        build: build,
        seed: () => const NamesState(names: given),
        act: (cubit) => cubit.rename(sectionId: 's-1', name: 'x'),
        expect: () => [
          const NamesState(names: given, failure: NamesFailureReason.badName),
        ],
        errors: () => [isA<NamesFailure>()],
        verify: (_) =>
            expect(log.lines, contains('WARNING name not given: badName')),
      );

      blocTest<NamesCubit, NamesState>(
        'the same failure twice in a row is heard twice',
        setUp: () =>
            when(() => repository.rename(sectionId: 's-1', name: 'x'))
                .thenThrow(const NamesFailure(NamesFailureReason.badName)),
        build: build,
        seed: () => const NamesState(names: given),
        act: (cubit) async {
          await cubit.rename(sectionId: 's-1', name: 'x');
          await cubit.rename(sectionId: 's-1', name: 'x');
        },
        expect: () => [
          const NamesState(names: given, failure: NamesFailureReason.badName),
          const NamesState(names: given),
          const NamesState(names: given, failure: NamesFailureReason.badName),
        ],
        errors: () => [isA<NamesFailure>(), isA<NamesFailure>()],
      );

      test('a cubit closed before the answer emits nothing more', () async {
        final answer = Completer<SectionNames>();
        when(() => repository.rename(sectionId: 's-1', name: 'Blue Two'))
            .thenAnswer((_) => answer.future);
        final cubit = build();

        final renaming = cubit.rename(sectionId: 's-1', name: 'Blue Two');
        await cubit.close();
        answer.complete(const SectionNames(name: 'Blue Two'));

        await expectLater(renaming, completes);
        expect(cubit.state, equals(const NamesState()));
      });
    });
  });
}
