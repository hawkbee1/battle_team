part of 'authentication_bloc.dart';

/// What the app asks of the account.
sealed class AuthenticationEvent extends Equatable {
  const new();

  @override
  List<Object?> get props => [];
}

/// Follow the repository's status, for as long as the bloc lives.
final class AuthenticationSubscriptionRequested extends AuthenticationEvent {
  /// Follow the status.
  const new();
}

/// Look for the session the last run left, at the start of the app.
final class AuthenticationRestoreRequested extends AuthenticationEvent {
  /// Look for the session.
  const new();
}

/// Log out; the state then follows the repository to unauthenticated, or
/// says why it could not, and the account stays signed in.
final class AuthenticationLogOutRequested extends AuthenticationEvent {
  /// Log out.
  const new();
}
