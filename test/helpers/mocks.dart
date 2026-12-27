import 'dart:async';

import 'package:appwrite_api_client/appwrite_api_client.dart';
import 'package:backend_status_repository/backend_status_repository.dart';
import 'package:battle_protocol/battle_protocol.dart';
import 'package:battle_team/authentication/authentication.dart';
import 'package:battle_team/backend_status/backend_status.dart';
import 'package:battle_team/battle/battle.dart';
import 'package:battle_team/battle/effects/bloc/battle_effects_bloc.dart';
import 'package:battle_team/battle_log/battle_log.dart';
import 'package:battle_team/clock/bloc/battle_clock_bloc.dart';
import 'package:battle_team/share/bloc/share_bloc.dart';
import 'package:battle_team/storage/bloc/storage_bloc.dart';
import 'package:bloc_test/bloc_test.dart';
import 'package:mocktail/mocktail.dart';

class MockBackendStatusRepository extends Mock
    implements BackendStatusRepository;

class MockBackendStatusCubit extends MockCubit<BackendStatusState>
    implements BackendStatusCubit;

/// A repository that sends no order unless a test says so.
class MockBattleRepository extends Mock implements BattleRepository {
  new() {
    when(() => battleId).thenReturn('b-1');
    when(() => sentOrders).thenAnswer((_) => const Stream.empty());
    when(() => refusedOrders).thenAnswer((_) => const Stream.empty());
  }
}

class MockAppwriteApiClient extends Mock implements AppwriteApiClient;

class MockAuthenticationRepository extends Mock
    implements AuthenticationRepository;

class MockAuthenticationBloc
    extends MockBloc<AuthenticationEvent, AuthenticationState>
    implements AuthenticationBloc;

class MockBattleLocator extends Mock implements BattleLocator;

class MockBattleEntryCubit extends MockCubit<BattleEntryState>
    implements BattleEntryCubit;

class MockBattleRepositoryFactory extends Mock
    implements BattleRepositoryFactory;

class MockBattleLogRepository extends Mock implements BattleLogRepository;

/// Registers the fallback values of the sealed types mocktail matches with
/// `any()`; call it once, in `setUpAll`.
void registerBattleFallbackValues() {
  registerFallbackValue(const Move(unitId: 'u', to: Position(0, 0, 0)));
  registerFallbackValue(const Position(0, 0, 0));
  registerFallbackValue(
    const ApView(value: 0, at: Duration.zero, perHour: 1, max: 1),
  );
  registerFallbackValue(const BattleTicked());
}

class MockBattleClockBloc extends MockBloc<BattleClockEvent, Duration?>
    implements BattleClockBloc;

class MockBattleEffectsBloc
    extends MockBloc<BattleEffectsEvent, BattleEffectsState>
    implements BattleEffectsBloc;

class MockBattleBloc extends MockBloc<BattleBlocEvent, BattleState>
    implements BattleBloc;

class MockStorageBloc extends MockBloc<StorageEvent, StorageState>
    implements StorageBloc;

class MockShareBloc extends MockBloc<ShareEvent, ShareState>
    implements ShareBloc;
