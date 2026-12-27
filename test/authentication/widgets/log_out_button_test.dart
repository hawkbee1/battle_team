import 'package:battle_team/authentication/authentication.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';

import '../../helpers/helpers.dart';

void main() {
  group(LogOutButton, () {
    late MockAuthenticationBloc bloc;

    setUp(() {
      bloc = MockAuthenticationBloc();
      when(() => bloc.state).thenReturn(
        const AuthenticationState(
          status: AuthenticationStatus.authenticated,
          accountId: 'u-1',
        ),
      );
    });

    testWidgets('M7.12 asks to log out when pressed', (tester) async {
      await tester.pumpApp(
        const Scaffold(body: LogOutButton()),
        authenticationBloc: bloc,
      );

      await tester.tap(find.text(tester.l10n.authenticationLogOut));

      verify(() => bloc.add(const AuthenticationLogOutRequested())).called(1);
    });

    testWidgets('as an icon, asks to log out when pressed', (tester) async {
      await tester.pumpApp(
        const Scaffold(body: LogOutButton(icon: true)),
        authenticationBloc: bloc,
      );

      await tester.tap(find.byTooltip(tester.l10n.authenticationLogOut));

      verify(() => bloc.add(const AuthenticationLogOutRequested())).called(1);
    });
  });
}
