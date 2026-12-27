import 'dart:async';

import 'package:appwrite_api_client/appwrite_api_client.dart';
import 'package:backend_status_repository/backend_status_repository.dart';
import 'package:battle_team/app/app.dart';
import 'package:battle_team/authentication/authentication.dart';
import 'package:battle_team/battle/battle.dart';
import 'package:battle_team/battle_log/battle_log.dart';
import 'package:battle_team/loading/loading.dart';
import 'package:battle_team/names/names.dart';
import 'package:battle_team/settings/cubit/settings_cubit.dart';
import 'package:battle_team/settings/data/player_settings.dart';
import 'package:battle_team/settings/data/player_settings_repository.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';

import '../../helpers/helpers.dart';

const _account = AppwriteAccount(id: 'u-1', email: 'a@x.local', name: 'Ada');

void main() {
  group(App, () {
    setUpAll(() => registerFallbackValue((battleId: '', mapId: '')));

    late MockAppwriteApiClient apiClient;
    late BackendStatusRepository backendStatusRepository;
    late MockBattleLocator battleLocator;

    setUp(() {
      apiClient = MockAppwriteApiClient();
      when(apiClient.currentAccount).thenAnswer((_) async => null);
      when(apiClient.signOut).thenAnswer((_) async {});
      backendStatusRepository = MockBackendStatusRepository();
      when(backendStatusRepository.checkConnection).thenAnswer((_) async {});
      // The settings the app keeps on the device: an empty store each test.
      emptyPreferences();
      battleLocator = MockBattleLocator();
      // No section in a running battle: the entry screen says so, and the
      // test needs no GPU.
      when(() => battleLocator.locate(any()))
          .thenAnswer((_) async => const <AccountBattle>[]);
    });

    // The repository is made inside the test, in its zone: `pump` flushes the
    // streams of what the test body made.
    Widget app() {
      final authenticationRepository = AuthenticationRepository(
        apiClient: apiClient,
      );
      addTearDown(authenticationRepository.close);
      return App(
        authenticationRepository: authenticationRepository,
        backendStatusRepository: backendStatusRepository,
        battleLocator: battleLocator,
        battleRepositoryFactory: BattleRepositoryFactory(
          apiClient: apiClient,
          endpoint: 'http://127.0.0.1:9/v1',
          projectId: 'hawkbee',
        ),
        battleLogRepository: AppwriteBattleLogRepository(apiClient: apiClient),
        namesRepository: AppwriteNamesRepository(apiClient: apiClient),
        settingsRepository: PlayerSettingsRepository(emptyPreferences()),
      );
    }

    Future<void> settle(WidgetTester tester) async {
      for (var i = 0; i < 4; i++) {
        await tester.pump();
      }
    }

    testWidgets('M7.12 waits for the session, then shows the sign-in page '
        'when there is none', (tester) async {
      final session = Completer<AppwriteAccount?>();
      when(apiClient.currentAccount).thenAnswer((_) => session.future);

      await tester.pumpWidget(app());
      expect(find.byType(AppView), findsOneWidget);
      expect(find.byType(LoadingScreen), findsOneWidget);
      expect(find.byType(SignInPage), findsNothing);

      session.complete(null);
      await settle(tester);

      expect(find.byType(SignInPage), findsOneWidget);
      expect(find.text(tester.l10n.backendStatusReachable), findsOneWidget);
      verifyNever(() => battleLocator.locate(any()));
    });

    testWidgets('M7.12 the session of the last run opens the battle of the '
        'account, with no sign-in page', (tester) async {
      when(apiClient.currentAccount).thenAnswer((_) async => _account);

      await tester.pumpWidget(app());
      await settle(tester);

      expect(find.byType(SignInPage), findsNothing);
      verify(() => battleLocator.locate('u-1')).called(1);
      expect(find.text(tester.l10n.battleEntryNone), findsOneWidget);
    });

    testWidgets('SOC-30 an account that is in no battle is shown the '
        'running battles to join, and the ones it is in marked', (
      tester,
    ) async {
      when(apiClient.currentAccount).thenAnswer((_) async => _account);
      when(() => battleLocator.locate('u-1')).thenAnswer(
        (_) async => const [
          (
            warId: 'w-1',
            battle: (battleId: 'b-1', mapId: 'saint_lo_1km'),
            joined: true,
          ),
          (
            warId: 'w-2',
            battle: (battleId: 'b-2', mapId: 'valley'),
            joined: true,
          ),
          (
            warId: 'w-3',
            battle: (battleId: 'b-3', mapId: 'saint_lo_1km'),
            joined: false,
          ),
          (
            warId: 'w-4',
            battle: (battleId: 'b-4', mapId: 'no_such_map'),
            joined: false,
          ),
        ],
      );

      await tester.pumpWidget(app());
      await settle(tester);

      expect(find.text(tester.l10n.battleEntryChoose), findsOneWidget);
      expect(find.text('War w-1'), findsOneWidget);
      expect(find.text('War w-3'), findsOneWidget);
      // The app has the map `saint_lo_1km` only: the others cannot be shown.
      expect(find.text(tester.l10n.battleEntryYouAreIn), findsOneWidget);
      expect(
        find.widgetWithText(FilledButton, tester.l10n.battleEntryJoin),
        findsOneWidget,
      );
      expect(find.text(tester.l10n.battleEntryNoMap), findsNWidgets(2));
      expect(find.byType(BattlePage), findsNothing);
    });

    testWidgets('M7.12 a log-out returns to the sign-in page, and a new '
        'sign-in finds the battle again', (tester) async {
      when(apiClient.currentAccount).thenAnswer((_) async => _account);
      await tester.pumpWidget(app());
      await settle(tester);

      await tester.tap(find.text(tester.l10n.authenticationLogOut));
      when(apiClient.currentAccount).thenAnswer((_) async => null);
      await settle(tester);

      verify(apiClient.signOut).called(1);
      expect(find.byType(SignInPage), findsOneWidget);

      when(
        () => apiClient.signIn(
          email: any(named: 'email'),
          password: any(named: 'password'),
        ),
      ).thenAnswer((_) async {
        when(apiClient.currentAccount).thenAnswer((_) async => _account);
      });
      await tester.enterText(
        find.widgetWithText(TextFormField, tester.l10n.authenticationEmail),
        'a@x.local',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, tester.l10n.authenticationPassword),
        'secret-123',
      );
      await tester.tap(
        find.widgetWithText(
          FilledButton,
          tester.l10n.authenticationSignInTitle,
        ),
      );
      await settle(tester);

      expect(find.byType(SignInPage), findsNothing);
      verify(() => battleLocator.locate('u-1')).called(2);
    });

    testWidgets('M7.12 speaks French with the Material localizations of '
        'material_ui', (tester) async {
      tester.platformDispatcher.localesTestValue = const [Locale('fr')];
      addTearDown(tester.platformDispatcher.clearLocalesTestValue);

      await tester.pumpWidget(app());
      await settle(tester);

      expect(find.text('Se connecter'), findsWidgets);
      expect(find.text('Connecté à Appwrite'), findsOneWidget);
      // The Material widgets draw with material_ui's own localizations.
      final material = MaterialLocalizations.of(
        tester.element(find.byType(Scaffold).first),
      );
      expect(material.backButtonTooltip, 'Retour');
    });

    testWidgets("M7.14 gives the whole app the player's settings, loaded from "
        'the device', (tester) async {
      await PlayerSettingsRepository(emptyPreferences())
          .save(const PlayerSettings(ambience: false));
      when(apiClient.ping).thenAnswer((_) async {});

      await tester.pumpWidget(App.fromApiClient(apiClient));
      await settle(tester);

      final settings = tester
          .element(find.byType(AppView))
          .read<SettingsCubit>();
      await settle(tester);
      expect(settings.state.ambience, isFalse);
    });

    testWidgets('M7.12 builds its repositories over the Appwrite client', (
      tester,
    ) async {
      when(apiClient.ping).thenAnswer((_) async {});

      await tester.pumpWidget(App.fromApiClient(apiClient));
      await settle(tester);

      // No session: the sign-in page, which checks the backend.
      expect(find.byType(SignInPage), findsOneWidget);
      verify(apiClient.ping).called(1);
      verify(apiClient.currentAccount).called(1);
    });

    testWidgets('M7.12 the playtest flavor signs in the account of its env '
        'file and plays the battle it names, with no sign-in page', (
      tester,
    ) async {
      when(apiClient.ping).thenAnswer((_) async {});
      when(
        () => apiClient.signIn(
          email: any(named: 'email'),
          password: any(named: 'password'),
        ),
      ).thenAnswer((_) async {
        when(apiClient.currentAccount).thenAnswer((_) async => _account);
      });

      await tester.pumpWidget(
        App.playtest(
          apiClient,
          const PlaytestSettings(
            email: 'blue@battleteam.local',
            password: 'pw',
            battleId: 'pt-1',
          ),
        ),
      );
      await settle(tester);

      verify(
        () => apiClient.signIn(email: 'blue@battleteam.local', password: 'pw'),
      ).called(1);
      expect(find.byType(SignInPage), findsNothing);
      // Whoever signed in plays the battle the tool set up: the battle page.
      expect(find.byType(BattlePage), findsOneWidget);
    });

    testWidgets('M7.12 the playtest account refused: the sign-in page '
        'shows', (tester) async {
      when(apiClient.ping).thenAnswer((_) async {});
      when(
        () => apiClient.signIn(
          email: any(named: 'email'),
          password: any(named: 'password'),
        ),
      ).thenThrow(
        const AppwriteSignInFailure(
          'wrong',
          kind: AppwriteFailureKind.unauthorized,
        ),
      );

      await tester.pumpWidget(
        App.playtest(
          apiClient,
          const PlaytestSettings(
            email: 'blue@battleteam.local',
            password: 'old',
            battleId: 'pt-1',
          ),
        ),
      );
      await settle(tester);

      expect(find.byType(SignInPage), findsOneWidget);
    });
  });
}
