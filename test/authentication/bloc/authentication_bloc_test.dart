import 'dart:async';

import 'package:battle_team/authentication/authentication.dart';
import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../../helpers/helpers.dart';

void main() {
  group(AuthenticationBloc, () {
    late MockAuthenticationRepository repository;
    late StreamController<AuthenticationStatus> statuses;

    setUp(() {
      repository = MockAuthenticationRepository();
      statuses = StreamController<AuthenticationStatus>.broadcast(sync: true);
      when(() => repository.currentStatus)
          .thenReturn(AuthenticationStatus.unknown);
      when(() => repository.accountId).thenReturn(null);
      when(() => repository.status).thenAnswer((_) => statuses.stream);
    });

    tearDown(() => statuses.close());

    AuthenticationBloc build() => AuthenticationBloc(repository: repository);

    group('constructor', () {
      test('starts at the status the repository has', () {
        when(() => repository.currentStatus)
            .thenReturn(AuthenticationStatus.authenticated);
        when(() => repository.accountId).thenReturn('u-1');
        when(() => repository.accountName).thenReturn('Ada');

        expect(
          build().state,
          equals(
            const AuthenticationState(
              status: AuthenticationStatus.authenticated,
              accountId: 'u-1',
              accountName: 'Ada',
            ),
          ),
        );
      });
    });

    group(AuthenticationSubscriptionRequested, () {
      blocTest<AuthenticationBloc, AuthenticationState>(
        'follows the status: in, then out',
        build: build,
        act: (bloc) async {
          bloc.add(const AuthenticationSubscriptionRequested());
          await pumpEventQueue();
          when(() => repository.accountId).thenReturn('u-1');
          statuses.add(AuthenticationStatus.authenticated);
          when(() => repository.accountId).thenReturn(null);
          statuses.add(AuthenticationStatus.unauthenticated);
        },
        expect: () => const [
          AuthenticationState(
            status: AuthenticationStatus.authenticated,
            accountId: 'u-1',
          ),
          AuthenticationState(status: AuthenticationStatus.unauthenticated),
        ],
      );

      test('stops listening when closed', () async {
        final bloc = build()..add(const AuthenticationSubscriptionRequested());
        await pumpEventQueue();
        expect(statuses.hasListener, isTrue);

        await bloc.close();

        expect(statuses.hasListener, isFalse);
      });
    });

    group(AuthenticationRestoreRequested, () {
      blocTest<AuthenticationBloc, AuthenticationState>(
        'looks for the session the last run left',
        setUp: () => when(repository.restore).thenAnswer((_) async {}),
        build: build,
        act: (bloc) => bloc.add(const AuthenticationRestoreRequested()),
        expect: () => const <AuthenticationState>[],
        verify: (_) => verify(repository.restore).called(1),
      );
    });

    group(AuthenticationLogOutRequested, () {
      blocTest<AuthenticationBloc, AuthenticationState>(
        'closes the session and reports nothing',
        setUp: () => when(repository.signOut).thenAnswer((_) async {}),
        build: build,
        act: (bloc) => bloc.add(const AuthenticationLogOutRequested()),
        expect: () => const <AuthenticationState>[],
        verify: (_) => verify(repository.signOut).called(1),
      );

      blocTest<AuthenticationBloc, AuthenticationState>(
        'says why it could not, each time',
        setUp: () => when(repository.signOut).thenThrow(
          const AuthenticationFailure(AuthenticationFailureReason.unreachable),
        ),
        build: build,
        act: (bloc) async {
          bloc.add(const AuthenticationLogOutRequested());
          await pumpEventQueue();
          bloc.add(const AuthenticationLogOutRequested());
        },
        expect: () => const [
          AuthenticationState(
            status: AuthenticationStatus.unknown,
            logOutFailure: AuthenticationFailureReason.unreachable,
          ),
          AuthenticationState(status: AuthenticationStatus.unknown),
          AuthenticationState(
            status: AuthenticationStatus.unknown,
            logOutFailure: AuthenticationFailureReason.unreachable,
          ),
        ],
      );
    });
  });

  group(AuthenticationState, () {
    test('is equal to a state with the same status and account', () {
      expect(
        const AuthenticationState(
          status: AuthenticationStatus.authenticated,
          accountId: 'u-1',
        ),
        equals(
          const AuthenticationState(
            status: AuthenticationStatus.authenticated,
            accountId: 'u-1',
          ),
        ),
      );
    });

    test('is not equal to a state with another account', () {
      expect(
        const AuthenticationState(
          status: AuthenticationStatus.authenticated,
          accountId: 'u-1',
        ),
        isNot(
          equals(
            const AuthenticationState(
              status: AuthenticationStatus.authenticated,
            ),
          ),
        ),
      );
    });
  });
}
