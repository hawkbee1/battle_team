part of 'authentication_bloc.dart';

/// {@template authentication_state}
/// Whether an account is signed in, and which one; and why the last log-out
/// failed, if it did.
/// {@endtemplate}
final class AuthenticationState extends Equatable {
  /// {@macro authentication_state}
  const new({
    required this.status,
    this.accountId,
    this.accountName,
    this.logOutFailure,
  });

  /// Whether an account is signed in.
  final AuthenticationStatus status;

  /// The signed-in account's ID; null unless [status] is authenticated.
  final String? accountId;

  /// The signed-in account's name; null unless [status] is authenticated.
  final String? accountName;

  /// Why the last log-out failed; null when none did.
  final AuthenticationFailureReason? logOutFailure;

  /// This state with [logOutFailure] given.
  AuthenticationState copyWith({
    required AuthenticationFailureReason? Function() logOutFailure,
  }) => AuthenticationState(
    status: status,
    accountId: accountId,
    accountName: accountName,
    logOutFailure: logOutFailure(),
  );

  @override
  List<Object?> get props => [status, accountId, accountName, logOutFailure];
}
