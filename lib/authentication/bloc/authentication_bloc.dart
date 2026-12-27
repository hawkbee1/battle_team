import 'package:battle_team/authentication/data/authentication_failure.dart';
import 'package:battle_team/authentication/data/authentication_repository.dart';
import 'package:bloc/bloc.dart';
import 'package:equatable/equatable.dart';

part 'authentication_event.dart';
part 'authentication_state.dart';

/// {@template authentication_bloc}
/// Whether an account is signed in, for the whole app: the gate shows the
/// sign-in pages until it is and the battle after, and the log-out buttons ask
/// it to close the session. It follows the repository (Observer).
///
/// It holds no password: the forms keep what is typed, and
/// `AuthenticationFormCubit` hands it to the repository.
/// {@endtemplate}
class AuthenticationBloc
    extends Bloc<AuthenticationEvent, AuthenticationState> {
  /// {@macro authentication_bloc}
  new({required AuthenticationRepository repository})
    : _repository = repository,
      super(
        AuthenticationState(
          status: repository.currentStatus,
          accountId: repository.accountId,
          accountName: repository.accountName,
        ),
      ) {
    on<AuthenticationSubscriptionRequested>(_onSubscriptionRequested);
    on<AuthenticationRestoreRequested>(_onRestoreRequested);
    on<AuthenticationLogOutRequested>(_onLogOutRequested);
  }

  final AuthenticationRepository _repository;

  Future<void> _onSubscriptionRequested(
    AuthenticationSubscriptionRequested event,
    Emitter<AuthenticationState> emit,
  ) => emit.forEach(
    _repository.status,
    onData: (status) => AuthenticationState(
      status: status,
      accountId: _repository.accountId,
      accountName: _repository.accountName,
    ),
  );

  Future<void> _onRestoreRequested(
    AuthenticationRestoreRequested event,
    Emitter<AuthenticationState> emit,
  ) => _repository.restore();

  Future<void> _onLogOutRequested(
    AuthenticationLogOutRequested event,
    Emitter<AuthenticationState> emit,
  ) async {
    // Cleared first, so that the same failure twice is heard twice.
    if (state.logOutFailure != null) {
      emit(state.copyWith(logOutFailure: () => null));
    }
    try {
      await _repository.signOut();
    } on AuthenticationFailure catch (failure) {
      emit(state.copyWith(logOutFailure: () => failure.reason));
    }
  }
}
