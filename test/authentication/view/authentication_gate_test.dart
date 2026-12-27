import 'dart:async';

import 'package:appwrite_api_client/appwrite_api_client.dart';
import 'package:battle_team/authentication/authentication.dart';
import 'package:battle_team/loading/loading.dart';
import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';

import '../../helpers/helpers.dart';

const _account = AppwriteAccount(id: 'u-1', email: 'a@x.local', name: 'Ada');

void main() {
  group(AuthenticationGate, () {
    group('by status', () {
      late MockAuthenticationRepository repository;
      late StreamController<AuthenticationStatus> statuses;
      late AuthenticationBloc bloc;

      setUp(() {
        repository = MockAuthenticationRepository();
        statuses = StreamController<AuthenticationStatus>.broadcast(sync: true);
        when(() => repository.status).thenAnswer((_) => statuses.stream);
        when(() => repository.accountId).thenReturn(null);
        when(() => repository.currentStatus)
            .thenReturn(AuthenticationStatus.unknown);
      });

      tearDown(() => statuses.close());

      Future<void> pumpGate(WidgetTester tester) async {
        // Not closed: closing the status stream in tearDown ends its
        // subscription, and a bloc made in the test's fake time cannot be
        // closed after it.
        bloc = AuthenticationBloc(repository: repository)
          ..add(const AuthenticationSubscriptionRequested());
        await tester.pumpApp(
          AuthenticationGate(
            signedIn: (context, accountId) => Text('signed in as $accountId'),
          ),
          authenticationRepository: repository,
          authenticationBloc: bloc,
        );
      }

      testWidgets('M7.12 waits while the session is looked for', (
        tester,
      ) async {
        await pumpGate(tester);

        expect(
          find.widgetWithText(LoadingScreen, tester.l10n.loadingStarting),
          findsOneWidget,
        );
        expect(find.byType(SignInPage), findsNothing);
        expect(find.textContaining('signed in as'), findsNothing);
      });

      testWidgets('M7.12 shows the sign-in page until an account is signed '
          'in', (tester) async {
        await pumpGate(tester);

        when(() => repository.accountId).thenReturn(null);
        statuses.add(AuthenticationStatus.unauthenticated);
        await tester.pump();

        expect(find.byType(SignInPage), findsOneWidget);
        expect(find.textContaining('signed in as'), findsNothing);
      });

      testWidgets('M7.12 the session of the last run opens the signed-in '
          'screen at once, with the account', (tester) async {
        when(() => repository.currentStatus)
            .thenReturn(AuthenticationStatus.authenticated);
        when(() => repository.accountId).thenReturn('u-1');

        await pumpGate(tester);

        expect(find.text('signed in as u-1'), findsOneWidget);
        expect(find.byType(SignInPage), findsNothing);
      });

      testWidgets('M7.12 goes in, and back to the sign-in page when the '
          'account is out', (tester) async {
        await pumpGate(tester);

        when(() => repository.accountId).thenReturn('u-1');
        statuses.add(AuthenticationStatus.authenticated);
        await tester.pump();
        expect(find.text('signed in as u-1'), findsOneWidget);

        when(() => repository.accountId).thenReturn(null);
        statuses.add(AuthenticationStatus.unauthenticated);
        await tester.pump();
        expect(find.byType(SignInPage), findsOneWidget);
        expect(find.textContaining('signed in as'), findsNothing);
      });

      testWidgets('M7.12 the sign-up page leaves when the account is in', (
        tester,
      ) async {
        await pumpGate(tester);
        statuses.add(AuthenticationStatus.unauthenticated);
        await tester.pump();
        await tester.tap(find.text(tester.l10n.authenticationGoToSignUp));
        await tester.pumpAndSettle();
        expect(find.byType(SignUpPage), findsOneWidget);

        when(() => repository.accountId).thenReturn('u-2');
        statuses.add(AuthenticationStatus.authenticated);
        await tester.pumpAndSettle();

        expect(find.byType(SignUpPage), findsNothing);
        expect(find.text('signed in as u-2'), findsOneWidget);
        expect(
          tester.state<NavigatorState>(find.byType(Navigator)).canPop(),
          isFalse,
        );
      });
    });

    group('when a log-out fails', () {
      Future<void> pumpFailed(
        WidgetTester tester,
        AuthenticationFailureReason reason, {
        Locale? locale,
      }) {
        const signedIn = AuthenticationState(
          status: AuthenticationStatus.authenticated,
          accountId: 'u-1',
        );
        final bloc = MockAuthenticationBloc();
        whenListen(
          bloc,
          Stream.value(signedIn.copyWith(logOutFailure: () => reason)),
          initialState: signedIn,
        );
        return tester.pumpApp(
          AuthenticationGate(
            signedIn: (context, accountId) =>
                Scaffold(body: Text('signed in as $accountId')),
          ),
          authenticationBloc: bloc,
          locale: locale,
        );
      }

      testWidgets('M7.12 says why, and the account stays', (tester) async {
        await pumpFailed(tester, AuthenticationFailureReason.unreachable);
        await tester.pump();

        expect(
          find.text(
            tester.l10n.authenticationLogOutFailed(
              tester.l10n.authenticationFailure('unreachable'),
            ),
          ),
          findsOneWidget,
        );
        expect(find.text('signed in as u-1'), findsOneWidget);
      });

      testWidgets('M7.12 speaks French', (tester) async {
        await pumpFailed(
          tester,
          AuthenticationFailureReason.other,
          locale: const Locale('fr'),
        );
        await tester.pump();

        expect(
          find.text(
            'Déconnexion impossible. Un problème est survenu. Réessayez plus '
            'tard.',
          ),
          findsOneWidget,
        );
      });
    });

    group('with the real repository', () {
      late MockAppwriteApiClient apiClient;
      late AuthenticationBloc bloc;

      setUp(() {
        apiClient = MockAppwriteApiClient();
      });

      // The repository and the bloc are made inside the test, in its zone:
      // `pump` flushes the streams of what the test body made.
      Future<void> pumpGate(WidgetTester tester) {
        final repository = AuthenticationRepository(apiClient: apiClient);
        // The bloc follows the repository's status until the repository
        // closes; made in the test's fake time, it cannot be closed after it.
        bloc = AuthenticationBloc(repository: repository)
          ..add(const AuthenticationSubscriptionRequested());
        addTearDown(repository.close);
        return tester.pumpApp(
          AuthenticationGate(
            signedIn: (context, accountId) => Scaffold(
              body: Column(
                children: [Text('in as $accountId'), const LogOutButton()],
              ),
            ),
          ),
          authenticationRepository: repository,
          authenticationBloc: bloc,
        );
      }

      testWidgets('M7.12 a session kept across restarts opens the signed-in '
          'screen, and a log-out returns to the sign-in page', (tester) async {
        when(apiClient.currentAccount).thenAnswer((_) async => _account);
        when(apiClient.signOut).thenAnswer((_) async {});
        await pumpGate(tester);
        expect(find.byType(LoadingScreen), findsOneWidget);

        bloc.add(const AuthenticationRestoreRequested());
        await tester.pump();
        await tester.pump();

        expect(find.text('in as u-1'), findsOneWidget);
        expect(find.byType(SignInPage), findsNothing);

        await tester.tap(find.text(tester.l10n.authenticationLogOut));
        await tester.pump();
        await tester.pump();

        verify(apiClient.signOut).called(1);
        expect(find.byType(SignInPage), findsOneWidget);
        expect(find.textContaining('in as'), findsNothing);
      });

      testWidgets('M7.12 no session at start shows the sign-in page, and a '
          'sign-in goes in', (tester) async {
        when(apiClient.currentAccount).thenAnswer((_) async => null);
        when(
          () => apiClient.signIn(
            email: any(named: 'email'),
            password: any(named: 'password'),
          ),
        ).thenAnswer((_) async {
          when(apiClient.currentAccount).thenAnswer((_) async => _account);
        });
        await pumpGate(tester);

        bloc.add(const AuthenticationRestoreRequested());
        await tester.pump();
        await tester.pump();
        expect(find.byType(SignInPage), findsOneWidget);

        await tester.enterText(
          find.widgetWithText(TextFormField, tester.l10n.authenticationEmail),
          'a@x.local',
        );
        await tester.enterText(
          find.widgetWithText(
            TextFormField,
            tester.l10n.authenticationPassword,
          ),
          'secret-123',
        );
        await tester.tap(
          find.widgetWithText(
            FilledButton,
            tester.l10n.authenticationSignInTitle,
          ),
        );
        await tester.pump();
        await tester.pump();
        await tester.pump();

        expect(find.text('in as u-1'), findsOneWidget);
      });
    });
  });
}
