import 'package:battle_team/names/names.dart';
import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';

import '../../helpers/helpers.dart';

class _MockNamesCubit extends MockCubit<NamesState> implements NamesCubit;

void main() {
  group(RenameDialog, () {
    late List<String?> answers;

    setUp(() => answers = []);

    Future<void> open(WidgetTester tester, {Locale? locale}) async {
      await tester.pumpApp(
        Builder(
          builder: (context) => TextButton(
            onPressed: () async => answers.add(
              await showDialog<String>(
                context: context,
                builder: (_) =>
                    const RenameDialog(title: 'Rename', current: 'Joe'),
              ),
            ),
            child: const Text('open'),
          ),
        ),
        locale: locale,
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
    }

    Future<void> type(WidgetTester tester, String text) async {
      await tester.enterText(find.byType(TextField), text);
      await tester.pump();
    }

    FilledButton save(WidgetTester tester) =>
        tester.widget(find.byType(FilledButton));

    testWidgets('starts from the current name', (tester) async {
      await open(tester);

      expect(find.text('Joe'), findsOneWidget);
    });

    testWidgets('saves the name typed, trimmed', (tester) async {
      await open(tester);

      await type(tester, '  Big Joe ');
      await tester.tap(find.text(tester.l10n.namesSave));
      await tester.pumpAndSettle();

      expect(answers, equals(['Big Joe']));
      expect(find.byType(RenameDialog), findsNothing);
    });

    testWidgets('Enter saves', (tester) async {
      await open(tester);

      await type(tester, 'Tiny');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();

      expect(answers, equals(['Tiny']));
    });

    testWidgets('Q-UNIT-34 a name of spaces cannot be saved, and says why', (
      tester,
    ) async {
      await open(tester);

      await type(tester, '   ');

      expect(save(tester).onPressed, isNull);
      expect(find.text(tester.l10n.namesInvalid('empty')), findsOneWidget);
    });

    testWidgets('Q-UNIT-34 a control character cannot be saved, and says '
        'why', (tester) async {
      await open(tester);

      await type(tester, 'a\tb');

      expect(save(tester).onPressed, isNull);
      expect(find.text(tester.l10n.namesInvalid('hidden')), findsOneWidget);
    });

    testWidgets('Q-UNIT-34 a bidirectional override cannot be saved', (
      tester,
    ) async {
      await open(tester);

      await type(tester, 'Joe\u202ex');

      expect(save(tester).onPressed, isNull);
    });

    testWidgets('Q-UNIT-34 Enter keeps the dialog open while the name cannot '
        'be given', (tester) async {
      await open(tester);

      await type(tester, '   ');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();

      expect(find.byType(RenameDialog), findsOneWidget);
      expect(answers, isEmpty);
    });

    testWidgets('Q-UNIT-34 the field keeps $maxNameLength characters at '
        'most', (tester) async {
      await open(tester);

      await type(tester, 'x' * (maxNameLength + 6));
      await tester.tap(find.text(tester.l10n.namesSave));
      await tester.pumpAndSettle();

      expect(answers, equals(['x' * maxNameLength]));
    });

    testWidgets('UNIT-45 Random name gives back the drawn name', (
      tester,
    ) async {
      await open(tester);

      await tester.tap(find.text(tester.l10n.namesRandom));
      await tester.pumpAndSettle();

      expect(answers, equals(['']));
    });

    testWidgets('Cancel gives nothing', (tester) async {
      await open(tester);

      await tester.tap(find.text(tester.l10n.namesCancel));
      await tester.pumpAndSettle();

      expect(answers, equals([null]));
    });

    testWidgets('is in French', (tester) async {
      await open(tester, locale: const Locale('fr'));
      await type(tester, '   ');

      expect(find.text(tester.l10n.namesRandom), findsOneWidget);
      expect(find.text(tester.l10n.namesCancel), findsOneWidget);
      expect(find.text(tester.l10n.namesSave), findsOneWidget);
      expect(find.text(tester.l10n.namesInvalid('empty')), findsOneWidget);
    });
  });

  group(RenameButton, () {
    late _MockNamesCubit cubit;

    setUp(() {
      cubit = _MockNamesCubit();
      whenListen(
        cubit,
        const Stream<NamesState>.empty(),
        initialState: const NamesState(),
      );
      when(
        () => cubit.rename(
          sectionId: any(named: 'sectionId'),
          name: any(named: 'name'),
          unitId: any(named: 'unitId'),
        ),
      ).thenAnswer((_) async {});
    });

    Future<void> pump(WidgetTester tester, RenameButton button) =>
        tester.pumpApp(
          BlocProvider<NamesCubit>.value(
            value: cubit,
            child: Scaffold(body: button),
          ),
        );

    Future<void> renameTo(
      WidgetTester tester,
      String tooltip,
      String name,
    ) async {
      await tester.tap(find.byTooltip(tooltip));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), name);
      await tester.tap(find.text(tester.l10n.namesSave));
      await tester.pumpAndSettle();
    }

    testWidgets('UNIT-45 renames the unit with the name typed', (tester) async {
      await pump(
        tester,
        const RenameButton(sectionId: 's-1', unitId: 'u-1', current: 'Joe'),
      );

      await renameTo(tester, tester.l10n.namesRenameUnit('Joe'), 'Big Joe');

      verify(
        () => cubit.rename(sectionId: 's-1', unitId: 'u-1', name: 'Big Joe'),
      ).called(1);
    });

    testWidgets('UNIT-46 renames the section', (tester) async {
      await pump(
        tester,
        const RenameButton(sectionId: 's-1', current: 'Falcon'),
      );

      await renameTo(tester, tester.l10n.namesRenameSection, 'Blue One');

      verify(() => cubit.rename(sectionId: 's-1', name: 'Blue One')).called(1);
    });

    testWidgets('UNIT-46 Random name asks for the drawn name back', (
      tester,
    ) async {
      await pump(
        tester,
        const RenameButton(sectionId: 's-1', current: 'Falcon'),
      );

      await tester.tap(find.byTooltip(tester.l10n.namesRenameSection));
      await tester.pumpAndSettle();
      await tester.tap(find.text(tester.l10n.namesRandom));
      await tester.pumpAndSettle();

      verify(() => cubit.rename(sectionId: 's-1', name: '')).called(1);
    });

    testWidgets('a cancelled dialog renames nothing', (tester) async {
      await pump(
        tester,
        const RenameButton(sectionId: 's-1', current: 'Falcon'),
      );

      await tester.tap(find.byTooltip(tester.l10n.namesRenameSection));
      await tester.pumpAndSettle();
      await tester.tap(find.text(tester.l10n.namesCancel));
      await tester.pumpAndSettle();

      verifyNever(
        () => cubit.rename(
          sectionId: any(named: 'sectionId'),
          name: any(named: 'name'),
          unitId: any(named: 'unitId'),
        ),
      );
    });

    testWidgets('a screen reader hears that the name is saved', (tester) async {
      await pump(
        tester,
        const RenameButton(sectionId: 's-1', current: 'Falcon'),
      );

      await renameTo(tester, tester.l10n.namesRenameSection, 'Blue One');

      expect(
        tester.takeAnnouncements(),
        contains(isAccessibilityAnnouncement(tester.l10n.namesSaved)),
      );
    });

    testWidgets('a failed rename announces nothing', (tester) async {
      when(() => cubit.state)
          .thenReturn(const NamesState(failure: NamesFailureReason.badName));
      await pump(
        tester,
        const RenameButton(sectionId: 's-1', current: 'Falcon'),
      );

      await renameTo(tester, tester.l10n.namesRenameSection, 'Blue One');

      expect(tester.takeAnnouncements(), isEmpty);
    });

    testWidgets('the pencil is a 48 dp target', (tester) async {
      await pump(
        tester,
        const RenameButton(sectionId: 's-1', current: 'Falcon'),
      );

      final size = tester.getSize(find.byType(IconButton));

      expect(size.width, greaterThanOrEqualTo(48));
      expect(size.height, greaterThanOrEqualTo(48));
    });
  });
}
