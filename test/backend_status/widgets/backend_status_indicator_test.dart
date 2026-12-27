import 'package:battle_team/backend_status/backend_status.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';

import '../../helpers/helpers.dart';

void main() {
  group(BackendStatusIndicator, () {
    late BackendStatusCubit cubit;

    setUp(() {
      cubit = MockBackendStatusCubit();
      when(() => cubit.checkConnection()).thenAnswer((_) async {});
    });

    Future<void> pumpIndicator(WidgetTester tester, BackendStatusState state) {
      when(() => cubit.state).thenReturn(state);
      return tester.pumpApp(
        // Built at run time, so that its constructor shows in the coverage.
        // ignore: prefer_const_constructors
        BlocProvider.value(value: cubit, child: BackendStatusIndicator()),
      );
    }

    testWidgets('shows a progress indicator while checking', (tester) async {
      await pumpIndicator(
        tester,
        const BackendStatusState(status: BackendStatus.checking),
      );

      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(find.text(tester.l10n.backendStatusChecking), findsOneWidget);
      expect(find.byType(IconButton), findsNothing);
    });

    testWidgets('shows that the backend is reachable', (tester) async {
      await pumpIndicator(
        tester,
        const BackendStatusState(status: BackendStatus.reachable),
      );

      expect(find.byIcon(Icons.cloud_done), findsOneWidget);
      expect(find.text(tester.l10n.backendStatusReachable), findsOneWidget);
    });

    testWidgets('M7.12 says in words that the backend is unreachable, '
        'with no technical text', (tester) async {
      await pumpIndicator(
        tester,
        const BackendStatusState(status: BackendStatus.unreachable),
      );

      expect(find.byIcon(Icons.cloud_off), findsOneWidget);
      expect(find.text(tester.l10n.backendStatusUnreachable), findsOneWidget);
      expect(find.byType(SelectableText), findsNothing);
    });

    testWidgets('checks again when the retry button is tapped', (tester) async {
      await pumpIndicator(
        tester,
        const BackendStatusState(status: BackendStatus.unreachable),
      );

      await tester.tap(find.byTooltip(tester.l10n.backendStatusRetryButton));

      verify(() => cubit.checkConnection()).called(1);
    });
  });
}
