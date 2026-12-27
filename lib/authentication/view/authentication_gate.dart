import 'package:battle_team/authentication/bloc/authentication_bloc.dart';
import 'package:battle_team/authentication/data/authentication_repository.dart';
import 'package:battle_team/authentication/view/sign_in_page.dart';
import 'package:battle_team/l10n/l10n.dart';
import 'package:battle_team/loading/loading.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

/// Builds what an account sees once it is signed in.
typedef SignedInBuilder = Widget Function(
  BuildContext context,
  String accountId,
);

/// {@template authentication_gate}
/// Shows the loading screen while the session of the last run is read, the
/// sign-in page until an account is signed in, and what
/// [signedIn] builds after: the first screen is decided by the session the
/// last run left, not by a tap. A log-out brings the sign-in page back and
/// drops what [signedIn] built with it; a log-out that failed says why, and
/// the account stays signed in. Needs an [AuthenticationBloc] above it.
/// {@endtemplate}
class AuthenticationGate extends StatelessWidget {
  /// {@macro authentication_gate}
  const new({required this.signedIn, super.key});

  /// Builds the screen of a signed-in account.
  final SignedInBuilder signedIn;

  @override
  Widget build(BuildContext context) {
    return BlocListener<AuthenticationBloc, AuthenticationState>(
      listenWhen: (previous, current) =>
          current.logOutFailure != null &&
          previous.logOutFailure != current.logOutFailure,
      listener: (context, state) {
        final l10n = context.l10n;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              l10n.authenticationLogOutFailed(
                l10n.authenticationFailure(state.logOutFailure!.name),
              ),
            ),
          ),
        );
      },
      child: BlocConsumer<AuthenticationBloc, AuthenticationState>(
        // The sign-up page sits on the sign-in page: once the account is in,
        // both leave.
        listenWhen: (previous, current) =>
            current.status == AuthenticationStatus.authenticated &&
            previous.status != AuthenticationStatus.authenticated,
        listener: (context, _) =>
            Navigator.of(context).popUntil((route) => route.isFirst),
        builder: (context, state) => switch (state) {
          AuthenticationState(status: AuthenticationStatus.unknown) => Scaffold(
            body: LoadingScreen(label: context.l10n.loadingStarting),
          ),
          AuthenticationState(
            status: AuthenticationStatus.authenticated,
            :final accountId?,
          ) =>
            signedIn(context, accountId),
          _ => const SignInPage(),
        },
      ),
    );
  }
}
